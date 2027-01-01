import Foundation
import Observation
import FirebaseAuth
import FirebaseFirestore

/// Takes the empty seat in `members` while a budget is being deleted, so nobody can join it with
/// the code halfway through.
private let closingMark = "closing"

/// Sign-in state and which shared household this phone belongs to.
@MainActor
@Observable
final class Session {
    enum Phase: Equatable {
        case loading
        case signedOut
        case needsHousehold(uid: String)
        case ready(uid: String, householdId: String)
    }

    /// Called after you leave a budget or delete your account. The iPhone app sets it to drop the
    /// reminders that name that budget's bills; the Mac leaves it nil.
    static var budgetGone: (@MainActor () -> Void)?

    private(set) var phase: Phase = .loading
    var busy = false
    var error: String?

    @ObservationIgnored private var authHandle: AuthStateDidChangeListenerHandle?
    @ObservationIgnored private var userListener: ListenerRegistration?
    @ObservationIgnored private let db = Firestore.firestore()

    init() {
        authHandle = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            self?.userChanged(user)
        }
    }

    deinit {
        if let authHandle { Auth.auth().removeStateDidChangeListener(authHandle) }
        userListener?.remove()
    }

    private func userChanged(_ user: User?) {
        userListener?.remove()
        guard let user else { phase = .signedOut; return }
        watchPerson(uid: user.uid)
    }

    /// Follows which budget this person is in. `left` is a budget they've just left: this phone's
    /// own copy can still name it until the server answers, and that mustn't open it again.
    private func watchPerson(uid: String, left: String? = nil) {
        userListener?.remove()
        userListener = db.collection("users").document(uid).addSnapshotListener(includeMetadataChanges: true) { [weak self] snap, err in
            guard let self else { return }
            // A budget that's only on this phone so far can't be opened: the rules check the server's
            // copy, so everything in it would be refused. Wait for the save to land.
            if snap?.metadata.hasPendingWrites == true { return }
            let fromServer: Bool = snap.map { !$0.metadata.isFromCache } ?? false
            if let hid = snap?.data()?["householdId"] as? String, !hid.isEmpty {
                if hid == left, !fromServer { return }
                self.move(to: .ready(uid: uid, householdId: hid))
            } else if err != nil || fromServer {
                // Only trust "no household" once the server has answered.
                self.move(to: .needsHousehold(uid: uid))
            }
        }
    }

    /// Sets the phase only when it changes, so the screens aren't rebuilt for nothing.
    private func move(to next: Phase) {
        if phase != next { phase = next }
    }

    // MARK: Account

    func signIn(email: String, password: String) async {
        await run { _ = try await Auth.auth().signIn(withEmail: email, password: password) }
    }

    func signUp(email: String, password: String) async {
        await run { _ = try await Auth.auth().createUser(withEmail: email, password: password) }
    }

    func resetPassword(email: String) async {
        await run { try await Auth.auth().sendPasswordReset(withEmail: email) }
        if error == nil { error = "Check your inbox for a reset link." }
    }

    func signOut() {
        try? Auth.auth().signOut()
    }

    // MARK: Household

    /// Starts a new shared budget. Its ID is the invite code your partner types in.
    func createHousehold(uid: String, myName: String, partnerName: String, currency: String) async {
        await run {
            let code = Session.makeCode()
            let hh = Household.new(uid: uid, nameA: myName, nameB: partnerName, currency: currency)
            let batch = self.db.batch()
            try batch.setData(from: hh, forDocument: self.db.collection("households").document(code))
            batch.setData(["householdId": code], forDocument: self.db.collection("users").document(uid))
            try await batch.commit()
        }
    }

    func joinHousehold(uid: String, code raw: String) async {
        let code = raw.uppercased().filter { !$0.isWhitespace && $0 != "-" }
        guard code.count >= 6 else { error = "That code looks too short."; return }
        await run {
            let house = self.db.collection("households").document(code)
            // Already one of its people (only they can read it): just open it again, as who they were.
            let mine: [String] = (try? await house.getDocument(source: .server))?.data()?["members"] as? [String] ?? []
            if !mine.contains(uid) {
                // You're B, or A when the person who started it has left. Who is free can't be read
                // before joining, so B is tried first.
                do {
                    try await self.join(house, uid: uid, as: .b)
                } catch let denied where Session.isDenied(denied) {
                    do {
                        try await self.join(house, uid: uid, as: .a)
                    } catch let denied where Session.isDenied(denied) {
                        throw Session.problem("No budget found for that code, it already has two people, or joining is off.")
                    }
                }
            }
            try await self.db.collection("users").document(uid).setData(["householdId": code])
        }
    }

    private func join(_ house: DocumentReference, uid: String, as who: Who) async throws {
        try await house.updateData(["members": FieldValue.arrayUnion([uid]), "memberWho.\(uid)": who.rawValue])
    }

    private static func isDenied(_ error: Error) -> Bool {
        let ns = error as NSError
        return ns.domain == FirestoreErrorDomain
            && (ns.code == FirestoreErrorCode.permissionDenied.rawValue || ns.code == FirestoreErrorCode.notFound.rawValue)
    }

    private static func problem(_ text: String) -> NSError {
        NSError(domain: "Twofold", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }

    /// Puts this account back to "start or join a budget" when its budget can't be opened.
    func forgetHousehold(uid: String) async {
        await run { try await self.db.collection("users").document(uid).setData(["householdId": ""]) }
    }

    /// Leaves the budget. With a partner in it, they keep it and you lose access: you're no longer
    /// one of its people, and its code stops working until they turn joining back on. On your own,
    /// nothing changes in the budget: it stays yours, and its code opens it again.
    func leaveHousehold(uid: String, householdId: String) async {
        await run {
            _ = try await Session.stepOut(self.db, uid: uid, householdId: householdId, deleting: false)
            Session.budgetGone?()
            // Moves on by itself: the listener from before doesn't always hear about the change.
            self.phase = .needsHousehold(uid: uid)
            self.watchPerson(uid: uid, left: householdId)
        }
    }

    // MARK: Delete account

    /// Deletes this account for good. A budget that's only yours goes with everything in it; one you
    /// share stays with your partner, without you. Asks Firebase for the password first, because it
    /// only deletes an account that has just signed in. Safe to run again if it stops halfway: the
    /// account itself goes last.
    func deleteAccount(password: String) async {
        await run {
            guard let user = Auth.auth().currentUser, let email = user.email else {
                throw Session.problem("Sign in again, then delete your account.")
            }
            do {
                _ = try await user.reauthenticate(with: EmailAuthProvider.credential(withEmail: email, password: password))
            } catch {
                // 17009 wrong password, 17004 invalid credential (what newer projects answer instead).
                let code = (error as NSError).code
                if code == 17009 || code == 17004 { throw Session.problem("That password isn’t right.") }
                throw error
            }
            let uid = user.uid
            // Every budget this account is one of, also one it left on its own without deleting it.
            let mine = try await self.db.collection("households").whereField("members", arrayContains: uid)
                .getDocuments(source: .server)
            for house in mine.documents {
                let shared = try await Session.stepOut(self.db, uid: uid, householdId: house.documentID, deleting: true)
                if !shared { try await self.deleteHousehold(house.reference) }
            }
            try await self.db.collection("users").document(uid).delete()
            try await user.delete()
            Session.budgetGone?()
        }
    }

    /// Everything kept under a household. Add a new collection here too, or it outlives the budget.
    static let collections = ["debts", "bills", "tx", "accounts", "goals", "goalPhotos", "planned", "events", "assets"]

    /// Deletes a budget: what's in it first, the household itself last. The household is what the
    /// rules check, so nothing under it could be deleted once it's gone.
    private func deleteHousehold(_ house: DocumentReference) async throws {
        for name in Session.collections {
            while true {
                let page = try await house.collection(name).limit(to: 200).getDocuments(source: .server)
                if page.documents.isEmpty { break }
                let batch = db.batch()
                for d in page.documents { batch.deleteDocument(d.reference) }
                try await batch.commit()
            }
        }
        try await house.delete()
    }

    /// Takes `uid` out of a shared budget and closes joining, in one go, so two people leaving at
    /// once can't both miss each other. True when someone else is still in it. When they're the only
    /// one, the budget stays theirs; with `deleting`, its empty seat is taken so nobody joins while
    /// it's being deleted. Not on the main actor: Firestore runs the block on its own queue.
    nonisolated private static func stepOut(_ db: Firestore, uid: String, householdId: String, deleting: Bool) async throws -> Bool {
        let house = db.collection("households").document(householdId)
        let person = db.collection("users").document(uid)
        let shared = try await db.runTransaction { (txn: Transaction, errorPointer: NSErrorPointer) -> Any? in
            let snap: DocumentSnapshot
            do {
                snap = try txn.getDocument(house)
            } catch let e as NSError {
                errorPointer?.pointee = e
                return nil
            }
            let members: [String] = snap.data()?["members"] as? [String] ?? []
            let others: [String] = members.filter { (m: String) -> Bool in m != uid && m != closingMark }
            if !others.isEmpty {
                txn.updateData(["members": others, "memberWho.\(uid)": FieldValue.delete(), "joinClosed": true],
                               forDocument: house)
            } else if deleting {
                txn.updateData(["members": [uid, closingMark]], forDocument: house)
            }
            if !others.isEmpty || !deleting {
                txn.setData(["householdId": ""], forDocument: person)
            }
            return !others.isEmpty
        }
        return (shared as? Bool) ?? false
    }

    private func run(_ work: @escaping () async throws -> Void) async {
        busy = true
        error = nil
        do { try await work() } catch { self.error = error.localizedDescription }
        busy = false
    }

    /// 8 characters without look-alikes (no 0/O, 1/I/L).
    static func makeCode() -> String {
        let chars = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")
        return String((0..<8).map { _ in chars.randomElement()! })
    }
}
