//
//  Store.swift
//  Spellbreak
//
//  The App Store unlock: a free week, then one purchase. Scheduled breaks are
//  what the unlock pays for — Test Break and Break Now always work.
//
//  App Store builds only (-DAPP_STORE, set by build-mas.sh). The website build
//  is always unlocked and never links StoreKit, carries no product IDs, and
//  contains no trial or purchase UI strings.
//

import Foundation
#if APP_STORE
import StoreKit
#endif

final class Store: ObservableObject {
    enum Access: Equatable {
        case checking              // StoreKit hasn't answered yet — bounded, never indefinite
        case unavailable           // verification failed/timed out with no prior verified access
        case notStarted
        case trial(endsAt: Date)
        case trialEnded
        case unlocked
    }

    /// Apple's sanctioned trial for a one-time unlock (App Review 3.1.1): a free
    /// non-consumable named "7-Day Trial". Its purchase date starts the clock, and
    /// as an App Store transaction it survives reinstalls and new Macs.
    static let trialProductID = "com.pabloalvarado.spellbreak.trial"
    static let unlockProductID = "com.pabloalvarado.spellbreak.unlock"

    static let didUnlockScheduledBreaks = Notification.Name("SpellbreakDidUnlockScheduledBreaks")

    #if APP_STORE

    @Published private(set) var access: Access = .checking
    @Published private(set) var trialProduct: Product?
    @Published private(set) var unlockProduct: Product?
    @Published private(set) var isPurchasing = false
    @Published private(set) var isRestoring = false
    @Published private(set) var isLoadingProducts = false
    @Published private(set) var pendingApproval = false
    @Published private(set) var verificationNeedsRetry = false
    @Published private(set) var problem: String?

    var isWorking: Bool { isPurchasing || isRestoring }

    private var transactionUpdates: Task<Void, Never>?
    private var trialExpiryTask: Task<Void, Never>?
    private var refreshGeneration = 0
    private var verifiedUnlockActive = false
    private var verifiedTrialStarted: Date?
    private var trialMonotonicDeadline: TimeInterval?

    // Bounded revalidation grace for a previously verified granting account.
    // Anchored to the persisted wall timestamp when access was last verified, so a
    // relaunch cannot renew it indefinitely.
    private static let revalidationGraceSec: TimeInterval = 6 * 60 * 60
    private let defaults = UserDefaults.standard
    private static let lastVerifiedGrantKey = "storeLastVerifiedGrantAt"
    private static let trialHighWaterKey = "storeTrialClockHighWater"
    private static let lastSeenUptimeKey = "storeLastSeenUptime"
    private static let lastSeenWallKey = "storeLastSeenWall"
    private static let productsTimeoutSec: TimeInterval = 15
    private static let refreshTimeoutSec: TimeInterval = 12
    private static let syncTimeoutSec: TimeInterval = 20

    /// Seven days. SPELLBREAK_TRIAL_SECONDS can shorten it only in a DEBUG build
    /// compiled with -DSPELLBREAK_TESTING for an isolated test configuration; release
    /// builds do not contain the override or its environment key at all.
    private let trialLength: TimeInterval = {
        let week: TimeInterval = 7 * 24 * 60 * 60
        #if DEBUG && SPELLBREAK_TESTING
        if let override = ProcessInfo.processInfo.environment["SPELLBREAK_TRIAL_SECONDS"]
            .flatMap({ TimeInterval($0) }), override.isFinite {
            return min(max(override, 1), week)
        }
        #endif
        return week
    }()

    init() {
        access = .checking
        // Purchases made elsewhere (another Mac, Family Sharing, a refund) land here.
        // This listener never awaits a refresh before reading the next event.
        transactionUpdates = Task.detached { [weak self] in
            for await update in Transaction.updates {
                guard let self else { break }
                await self.handle(update)
            }
        }
        Task { [weak self] in
            await self?.reconcileUnfinishedTransactions()
            await self?.refresh()
            await self?.loadProducts()
        }
    }

    deinit {
        transactionUpdates?.cancel()
        trialExpiryTask?.cancel()
    }

    /// `access`, reading an expired trial as ended without waiting for a refresh.
    /// Live expiry is driven by a monotonic uptime deadline so wall-clock changes
    /// cannot extend or shorten a running trial.
    var currentAccess: Access {
        if case .trial(let endsAt) = access {
            if let deadline = trialMonotonicDeadline {
                if ProcessInfo.processInfo.systemUptime >= deadline {
                    return .trialEnded
                }
            } else if Date() >= endsAt {
                return .trialEnded
            }
        }
        return access
    }

    /// Scheduled breaks are what the unlock pays for. `.checking` is bounded:
    /// only a previously verified granting account keeps access while StoreKit is
    /// revalidating, and only until the anchored grace window expires.
    var allowsScheduledBreaks: Bool {
        switch currentAccess {
        case .trial, .unlocked:
            return true
        case .checking:
            return hasActiveRevalidationGrace()
        case .notStarted, .trialEnded, .unavailable:
            return false
        }
    }

    private func hasActiveRevalidationGrace(now: Date = Date()) -> Bool {
        let anchor = defaults.double(forKey: Self.lastVerifiedGrantKey)
        guard anchor.isFinite, anchor > 0 else { return false }
        let age = now.timeIntervalSince1970 - anchor
        return age >= -300 && age < Self.revalidationGraceSec
    }

    var trialDaysLeft: Int? {
        guard case .trial(let endsAt) = currentAccess else { return nil }
        let raw = Int(ceil(endsAt.timeIntervalSinceNow / 86_400))
        return min(7, max(1, raw))
    }

    // MARK: - Actions

    @MainActor
    func startTrial() async {
        guard !isPurchasing, !isRestoring, !pendingApproval else { return }
        guard let trialProduct, unlockProduct != nil else {
            await loadProducts()
            return
        }
        await purchase(trialProduct)
    }

    @MainActor
    func unlock() async {
        guard !isPurchasing, !isRestoring, !pendingApproval else { return }
        guard let unlockProduct else {
            await loadProducts()
            return
        }
        await purchase(unlockProduct)
    }

    @MainActor
    func restore() async {
        guard !isRestoring else { return }
        isRestoring = true
        defer { isRestoring = false }
        problem = nil

        var syncError: String?
        var userCancelled = false
        do {
            let result = await Self.race(timeout: Self.syncTimeoutSec) {
                do {
                    try await AppStore.sync()
                    return true
                } catch StoreKitError.userCancelled {
                    return false
                } catch {
                    throw error
                }
            }
            switch result {
            case .value(true):
                break
            case .value(false):
                userCancelled = true
            case .timedOut:
                syncError = "App Store connection unavailable. Restore can resume later."
            case .failed:
                syncError = "App Store connection unavailable. Restore can resume later."
            }
        }
        await refresh()
        if syncError == nil && (trialProduct == nil || unlockProduct == nil) {
            await loadProducts()
        }
        if let syncError {
            problem = syncError
        } else if !userCancelled && problem == nil && verificationNeedsRetry {
            problem = "App Store verification could not complete. Try Restore again shortly."
        } else if !userCancelled && !allowsScheduledBreaks && problem == nil {
            if case .trialEnded = currentAccess {
                problem = "No active unlock found. The free week has ended; Unlock keeps scheduled breaks."
            } else {
                problem = "No previous purchase found for this Apple Account."
            }
        }
    }

    @MainActor
    private func purchase(_ product: Product) async {
        guard !isPurchasing, !isRestoring, !pendingApproval else { return }
        isPurchasing = true
        defer { isPurchasing = false }
        problem = nil

        do {
            switch try await product.purchase() {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    // Apply verified entitlement before finishing so a crash between
                    // delivery and finish cannot lose the unlock.
                    applyVerifiedTransaction(transaction)
                    await transaction.finish()
                case .unverified:
                    verificationNeedsRetry = true
                    problem = "Purchase verification could not complete. Use Restore to try again."
                }
            case .pending:
                pendingApproval = true
                problem = "Purchase awaiting approval."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            problem = "Purchase unavailable right now."
        }
    }

    // MARK: - StoreKit Transaction Delivery

    @MainActor
    private func handle(_ update: VerificationResult<Transaction>) async {
        switch update {
        case .verified(let transaction):
            guard transaction.productID == Store.trialProductID
                || transaction.productID == Store.unlockProductID else {
                await transaction.finish() // unrelated product: ignore, never apply
                return
            }
            pendingApproval = false
            applyVerifiedTransaction(transaction)
            await transaction.finish()
        case .unverified:
            verificationNeedsRetry = true
            problem = "Purchase verification could not complete. Use Restore to try again."
            // Do not block transaction delivery waiting on a possibly hung refresh.
            Task { [weak self] in
                await self?.refresh()
            }
        }
    }

    @MainActor
    private func reconcileUnfinishedTransactions() async {
        for await result in Transaction.unfinished {
            if case .verified(let transaction) = result,
               transaction.productID == Store.trialProductID || transaction.productID == Store.unlockProductID {
                applyVerifiedTransaction(transaction)
                await transaction.finish()
            }
        }
    }

    /// The single mutation point for verified StoreKit transactions. Bumps the
    /// generation so any older in-flight snapshot read is discarded.
    @MainActor
    private func applyVerifiedTransaction(_ transaction: Transaction) {
        refreshGeneration += 1
        let revoked = transaction.revocationDate != nil
        switch transaction.productID {
        case Store.unlockProductID:
            verifiedUnlockActive = !revoked
        case Store.trialProductID:
            verifiedTrialStarted = revoked ? nil : transaction.originalPurchaseDate
        default:
            return
        }
        resolvePublishedAccess(fromVerifiedState: true)
    }

    // MARK: - Entitlement Snapshots

    private struct EntitlementSnapshot {
        var unlocked = false
        var trialStarted: Date?
        var sawUnverified = false
    }

    private enum CollectOutcome {
        case snapshot(EntitlementSnapshot)
        case timedOut
    }

    /// One entitlement owner: every passive read is generation-checked, and only
    /// the newest generation may publish. A slow older read can never overwrite a
    /// newer purchase, revocation or expiry.
    @MainActor
    func refresh() async {
        refreshGeneration += 1
        let generation = refreshGeneration
        let outcome = await Self.collectEntitlements(timeout: Self.refreshTimeoutSec)
        guard generation == refreshGeneration else { return }

        switch outcome {
        case .snapshot(let snapshot):
            if snapshot.sawUnverified && !snapshot.unlocked && snapshot.trialStarted == nil {
                // Verification failure is not confirmed absence: keep any existing
                // verified state, flag retry, and fail closed when no grace remains.
                verificationNeedsRetry = true
                problem = "App Store verification could not complete. Try Restore again shortly."
                if case .checking = access, !hasActiveRevalidationGrace() {
                    access = .unavailable
                }
                return
            }
            verifiedUnlockActive = snapshot.unlocked
            verifiedTrialStarted = snapshot.trialStarted
            resolvePublishedAccess(fromVerifiedState: true)
        case .timedOut:
            // Unknown, not absence. Ignore any later result from this generation.
            refreshGeneration += 1
            verificationNeedsRetry = true
            problem = "App Store did not respond. Scheduled breaks pause until verification completes."
            if case .checking = access, !hasActiveRevalidationGrace() {
                access = .unavailable
            }
        }
    }

    /// Resolve the published access from the verified entitlement state. When
    /// `fromVerifiedState` is true the result is a confirmed snapshot (not a guess).
    @MainActor
    private func resolvePublishedAccess(fromVerifiedState: Bool) {
        let now = max(Date(), persistedClockHighWater())

        let resolved: Access
        if verifiedUnlockActive {
            resolved = .unlocked
        } else if let started = verifiedTrialStarted {
            // Impossible chronology (purchase dated in the future) is flagged for
            // revalidation instead of granting a fresh week.
            if started.timeIntervalSince(now) > 300 {
                verificationNeedsRetry = true
                problem = "Purchase date could not be validated. Try Restore again shortly."
                if case .checking = access {
                    access = .unavailable
                }
                return
            }
            let endsAt = started.addingTimeInterval(trialLength)
            resolved = now < endsAt ? .trial(endsAt: endsAt) : .trialEnded
        } else {
            resolved = .notStarted
        }

        let previousAccess = currentAccess
        if fromVerifiedState {
            verificationNeedsRetry = false
            pendingApproval = false
            if let existing = problem {
                let lower = existing.lowercased()
                let isRecoverableStoreStatus = lower.contains("verification")
                    || lower.contains("app store")
                    || lower.contains("awaiting approval")
                    || lower.contains("purchase unavailable")
                    || lower.contains("purchase date could not")
                let isGranted: Bool
                switch resolved {
                case .unlocked, .trial: isGranted = true
                default: isGranted = false
                }
                // A clean verified snapshot clears stale recoverable status or any
                // "no previous purchase" message once access is actually granted.
                if isRecoverableStoreStatus || (isGranted && lower.contains("no previous purchase")) {
                    problem = nil
                }
            }
        }

        // Observe the clock AFTER clearing recoverable status so a detected anomaly
        // is not immediately wiped by the verified snapshot it traveled with.
        if recordClockObservation() {
            verificationNeedsRetry = true
            problem = "System clock changed. Checking the App Store again."
        }

        access = resolved
        switch resolved {
        case .trial(let endsAt):
            persistGrantAnchor(now: now)
            scheduleTrialExpiry(endsAt: endsAt, trustedNow: now)
        case .unlocked:
            persistGrantAnchor(now: now)
            trialExpiryTask?.cancel()
            trialExpiryTask = nil
            trialMonotonicDeadline = nil
        case .notStarted, .trialEnded, .unavailable, .checking:
            clearGrantAnchor()
            trialExpiryTask?.cancel()
            trialExpiryTask = nil
            trialMonotonicDeadline = nil
        }

        if (previousAccess == .notStarted || previousAccess == .trialEnded || previousAccess == .unavailable)
            && allowsScheduledBreaks {
            NotificationCenter.default.post(name: Store.didUnlockScheduledBreaks, object: nil)
        }
    }

    @MainActor
    private func scheduleTrialExpiry(endsAt: Date, trustedNow: Date) {
        trialExpiryTask?.cancel()
        trialExpiryTask = nil
        let remaining = min(trialLength, max(0.1, endsAt.timeIntervalSince(trustedNow)))
        trialMonotonicDeadline = ProcessInfo.processInfo.systemUptime + remaining
        trialExpiryTask = Task { [weak self] in
            let nanos = UInt64(min(remaining, 8 * 24 * 60 * 60) * 1_000_000_000)
            try? await Task.sleep(nanoseconds: nanos)
            guard !Task.isCancelled else { return }
            await self?.trialDidExpire()
        }
    }

    @MainActor
    private func trialDidExpire() async {
        guard case .trial = access else { return }
        // Publish the ended state immediately so the menu/timer update now, then
        // reconcile with the App Store. A renewed unlock restores access.
        trialMonotonicDeadline = nil
        if verifiedUnlockActive {
            access = .unlocked
        } else {
            access = .trialEnded
            clearGrantAnchor()
        }
        await refresh()
    }

    // MARK: - Clock Discipline

    private func persistedClockHighWater() -> Date {
        let stored = defaults.double(forKey: Self.trialHighWaterKey)
        guard stored.isFinite, stored > 0 else { return Date.distantPast }
        return Date(timeIntervalSince1970: stored)
    }

    /// Records the wall clock high-water mark and detects an implausible jump
    /// against monotonic uptime on the same boot. Returns true when revalidation
    /// should be flagged; monotonic deadlines remain authoritative regardless.
    private func recordClockObservation() -> Bool {
        let now = Date()
        let wall = now.timeIntervalSince1970
        let uptime = ProcessInfo.processInfo.systemUptime
        let lastWall = defaults.double(forKey: Self.lastSeenWallKey)
        let lastUptime = defaults.double(forKey: Self.lastSeenUptimeKey)
        var anomaly = false
        if lastWall > 0, lastUptime > 0, uptime >= lastUptime {
            let drift = (wall - lastWall) - (uptime - lastUptime)
            if abs(drift) > 300 {
                anomaly = true
            }
        }
        let highWater = max(defaults.double(forKey: Self.trialHighWaterKey), wall)
        defaults.set(highWater, forKey: Self.trialHighWaterKey)
        defaults.set(wall, forKey: Self.lastSeenWallKey)
        defaults.set(uptime, forKey: Self.lastSeenUptimeKey)
        return anomaly
    }

    private func persistGrantAnchor(now: Date) {
        defaults.set(now.timeIntervalSince1970, forKey: Self.lastVerifiedGrantKey)
    }

    private func clearGrantAnchor() {
        defaults.removeObject(forKey: Self.lastVerifiedGrantKey)
    }

    // MARK: - Async Helpers

    private static func collectEntitlements(timeout: TimeInterval) async -> CollectOutcome {
        let result = await race(timeout: timeout) {
            var snapshot = EntitlementSnapshot()
            for await entitlement in Transaction.currentEntitlements {
                switch entitlement {
                case .verified(let transaction):
                    guard transaction.revocationDate == nil else { continue }
                    switch transaction.productID {
                    case Store.unlockProductID:
                        snapshot.unlocked = true
                    case Store.trialProductID:
                        snapshot.trialStarted = transaction.originalPurchaseDate
                    default:
                        break
                    }
                case .unverified:
                    snapshot.sawUnverified = true
                }
            }
            return snapshot
        }
        switch result {
        case .value(let snapshot):
            return .snapshot(snapshot)
        case .timedOut, .failed:
            return .timedOut
        }
    }

    private enum RaceResult<T> {
        case value(T)
        case timedOut
        case failed
    }

    /// Runs work to completion or returns `.timedOut`, without letting a hung
    /// iterator keep the caller suspended forever.
    private static func race<T>(timeout: TimeInterval, _ work: @escaping () async throws -> T) async -> RaceResult<T> {
        await withCheckedContinuation { (continuation: CheckedContinuation<RaceResult<T>, Never>) in
            let box = ResumeOnce(continuation: continuation)
            Task.detached {
                do {
                    let value = try await work()
                    box.finish(.value(value))
                } catch {
                    box.finish(.failed)
                }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                box.finish(.timedOut)
            }
        }
    }

    private final class ResumeOnce<T>: @unchecked Sendable {
        private let lock = NSLock()
        private var resumed = false
        private let continuation: CheckedContinuation<RaceResult<T>, Never>

        init(continuation: CheckedContinuation<RaceResult<T>, Never>) {
            self.continuation = continuation
        }

        func finish(_ result: RaceResult<T>) {
            lock.lock()
            defer { lock.unlock() }
            guard !resumed else { return }
            resumed = true
            continuation.resume(returning: result)
        }
    }

    // MARK: - Products

    @MainActor
    func loadProducts() async {
        guard !isLoadingProducts else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }

        let result = await Self.race(timeout: Self.productsTimeoutSec) {
            try await Product.products(for: [Store.trialProductID, Store.unlockProductID])
        }
        switch result {
        case .value(let products):
            trialProduct = products.first { $0.id == Store.trialProductID }
            unlockProduct = products.first { $0.id == Store.unlockProductID }
            if trialProduct == nil || unlockProduct == nil {
                problem = "App Store did not return all purchase options. Try again shortly."
            } else if problem?.contains("purchase options") == true || problem?.contains("App Store connection") == true {
                problem = nil
            }
        case .timedOut, .failed:
            problem = "App Store connection unavailable. Purchases can resume later."
        }
    }

    #else

    // MARK: - Direct Build
    // The website build is always unlocked. It carries no StoreKit import, no
    // product identifiers, no trial or purchase code, and no purchase UI strings.

    @Published private(set) var access: Access = .unlocked
    @Published private(set) var problem: String?
    var isWorking: Bool { false }
    var isLoadingProducts: Bool { false }

    var currentAccess: Access { .unlocked }
    var allowsScheduledBreaks: Bool { true }
    var trialDaysLeft: Int? { nil }

    func startTrial() async {}
    func unlock() async {}
    func restore() async {}
    func refresh() async {}
    func loadProducts() async {}

    #endif
}
