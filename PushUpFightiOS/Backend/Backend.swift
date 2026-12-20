import Foundation
import UIKit
import FirebaseFirestore

/// Um pedido recebido: desafio de duelo ou pedido de amizade (coleção "requests").
struct RequestItem: Identifiable, Equatable {
    let id: String
    let type: String
    let from: String
    let fromName: String
    let fromAvatar: Int
    let matchId: String
    let status: String
    let sentMillis: Int64

    static let challengeLife: Int64 = 3 * 60 * 1000   // um desafio mais velho que isso não pode ser aceito

    var isChallenge: Bool { type == "challenge" }
    var displayName: String { fromName.trimmingCharacters(in: .whitespaces).isEmpty ? "Alguém" : fromName }

    /// Quanto tempo ainda resta para aceitar (em ms, nunca mais que o máximo).
    var remaining: Int64 {
        if sentMillis == 0 { return Self.challengeLife }
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return min(Self.challengeLife - (now - sentMillis), Self.challengeLife)
    }
    var isExpired: Bool { isChallenge && remaining <= 0 }

    init?(_ doc: DocumentSnapshot) {
        guard let d = doc.data() else { return nil }
        id = doc.documentID
        type = d["type"] as? String ?? ""
        from = d["from"] as? String ?? ""
        fromName = d["fromName"] as? String ?? ""
        fromAvatar = (d["fromAvatar"] as? NSNumber)?.intValue ?? 0
        matchId = d["matchId"] as? String ?? ""
        status = d["status"] as? String ?? ""
        // usa a hora do servidor (a do celular de quem desafiou pode estar errada)
        if let ts = d["sentAt"] as? Timestamp {
            sentMillis = Int64(ts.dateValue().timeIntervalSince1970 * 1000)
        } else {
            sentMillis = (d["createdAt"] as? NSNumber)?.int64Value ?? 0
        }
    }
}

struct FriendItem: Identifiable {
    let id: String
    let name: String
    let avatar: Int
}

struct RankEntry: Identifiable {
    let id: String
    let name: String
    let avatar: Int
    let photo: UIImage?
    let frame: Int
    let font: Int
    let points: Int
}

/// Nome, emoji, foto, fonte e decoração de um jogador (guardado por alguns minutos).
struct UserEntry {
    var name: String?
    var avatar: Int
    var photo: UIImage?
    var font: Int
    var frame: Int
    var loadedAt = Date()
}

final class Backend {
    static let shared = Backend()
    private var db: Firestore { Firestore.firestore() }
    private var cache: [String: UserEntry] = [:]
    private let cacheLife: TimeInterval = 5 * 60

    // MARK: - Conta

    /// Sorteia um ID de 5 dígitos; se alguém já tem, tenta de novo.
    func createUser(name: String, avatar: Int, photo: String) async throws -> String {
        while true {
            let id = String(10000 + Int.random(in: 0..<90000))
            let ref = db.collection("users").document(id)
            let created: Bool = try await withCheckedThrowingContinuation { cont in
                db.runTransaction({ (transaction, errorPointer) -> Any? in
                    let snap: DocumentSnapshot
                    do { snap = try transaction.getDocument(ref) } catch let e as NSError {
                        errorPointer?.pointee = e
                        return nil
                    }
                    if snap.exists { return false }
                    var data: [String: Any] = ["name": name, "avatar": avatar]
                    if !photo.isEmpty { data["photo"] = photo }
                    transaction.setData(data, forDocument: ref)
                    return true
                }, completion: { result, error in
                    if let error = error { cont.resume(throwing: error) }
                    else { cont.resume(returning: (result as? Bool) ?? false) }
                })
            }
            if created { return id }
        }
    }

    /// Manda nome, emoji, foto, fonte e decoração para o servidor.
    func pushLook() {
        let p = Profile.shared
        guard p.exists else { return }
        var data: [String: Any] = ["name": p.name, "avatar": p.avatar, "font": p.font, "frame": p.frame]
        data["photo"] = p.photo.isEmpty ? FieldValue.delete() : p.photo
        db.collection("users").document(p.id).setData(data, merge: true)
        forget(p.id)
    }

    /// Manda os pontos de flexão e de agachamento para o ranking online.
    func syncRanking() {
        let p = Profile.shared
        guard p.exists else { return }
        var data: [String: Any] = ["points": p.points, "wins": p.wins]
        for e in Exercise.all {
            data["points_" + e] = p.pointsIn(e)
            data["wins_" + e] = p.winsIn(e)
        }
        db.collection("users").document(p.id).setData(data, merge: true)
    }

    // MARK: - Dados de outros jogadores

    func forget(_ id: String) { cache[id] = nil }

    func user(_ id: String) async -> UserEntry? {
        if id.isEmpty { return nil }
        if let c = cache[id], Date().timeIntervalSince(c.loadedAt) < cacheLife { return c }
        guard let doc = try? await db.collection("users").document(id).getDocument(),
              doc.exists, let d = doc.data() else { return nil }
        let entry = UserEntry(name: d["name"] as? String,
                              avatar: (d["avatar"] as? NSNumber)?.intValue ?? 0,
                              photo: PhotoUtil.decode(d["photo"] as? String),
                              font: (d["font"] as? NSNumber)?.intValue ?? 0,
                              frame: Frames.clean((d["frame"] as? NSNumber)?.intValue ?? 0))
        cache[id] = entry
        return entry
    }

    func userExists(_ id: String) async throws -> Bool {
        try await db.collection("users").document(id).getDocument().exists
    }

    func areFriends(me: String, other: String) async throws -> Bool {
        try await db.collection("users").document(me).collection("friends").document(other)
            .getDocument().exists
    }

    // MARK: - Ranking

    func ranking(exercise: String) async throws -> [RankEntry] {
        let snap = try await db.collection("users")
            .order(by: "points_" + exercise, descending: true)
            .limit(to: 50).getDocuments()
        return snap.documents.compactMap { doc in
            let d = doc.data()
            let points = (d["points_" + exercise] as? NSNumber)?.intValue ?? 0
            if points <= 0 { return nil }
            return RankEntry(id: doc.documentID,
                             name: d["name"] as? String ?? "Jogador",
                             avatar: (d["avatar"] as? NSNumber)?.intValue ?? 0,
                             photo: PhotoUtil.decode(d["photo"] as? String),
                             frame: Frames.clean((d["frame"] as? NSNumber)?.intValue ?? 0),
                             font: (d["font"] as? NSNumber)?.intValue ?? 0,
                             points: points)
        }
    }

    // MARK: - Amigos

    func listenFriends(me: String, _ handler: @escaping ([FriendItem]) -> Void) -> ListenerRegistration {
        db.collection("users").document(me).collection("friends").addSnapshotListener { snap, _ in
            guard let snap = snap else { return }
            handler(snap.documents.map {
                FriendItem(id: $0.documentID,
                           name: $0.data()["name"] as? String ?? "",
                           avatar: ($0.data()["avatar"] as? NSNumber)?.intValue ?? 0)
            })
        }
    }

    func sendFriendRequest(to friendId: String) async throws {
        let p = Profile.shared
        let data: [String: Any] = [
            "type": "friend", "status": "pending",
            "from": p.id, "fromName": p.name, "fromAvatar": p.avatar,
            "to": friendId,
            "createdAt": Int64(Date().timeIntervalSince1970 * 1000),
            "sentAt": FieldValue.serverTimestamp()
        ]
        try await db.collection("requests").document("friend_\(p.id)_\(friendId)").setData(data)
    }

    // MARK: - Pedidos recebidos

    func listenRequests(to me: String, _ handler: @escaping ([RequestItem]) -> Void) -> ListenerRegistration {
        db.collection("requests")
            .whereField("to", isEqualTo: me)
            .whereField("status", isEqualTo: "pending")
            .addSnapshotListener { snap, _ in
                guard let snap = snap else { return }
                handler(snap.documents.compactMap { RequestItem($0) })
            }
    }

    func decline(requestId: String) {
        db.collection("requests").document(requestId).updateData(["status": "declined"])
    }

    /// Aceita só se o desafio ainda estiver pendente (quem desafiou pode ter cancelado).
    func acceptChallenge(_ request: RequestItem) async throws -> Bool {
        let ref = db.collection("requests").document(request.id)
        return try await withCheckedThrowingContinuation { cont in
            db.runTransaction({ (transaction, errorPointer) -> Any? in
                let fresh: DocumentSnapshot
                do { fresh = try transaction.getDocument(ref) } catch let e as NSError {
                    errorPointer?.pointee = e
                    return nil
                }
                guard let item = RequestItem(fresh), item.status == "pending", !item.isExpired else {
                    return false
                }
                transaction.updateData(["status": "accepted"], forDocument: ref)
                return true
            }, completion: { result, error in
                if let error = error { cont.resume(throwing: error) }
                else { cont.resume(returning: (result as? Bool) ?? false) }
            })
        }
    }

    func acceptFriend(_ request: RequestItem) async throws {
        let p = Profile.shared
        let batch = db.batch()
        let users = db.collection("users")
        batch.setData(["name": request.fromName, "avatar": request.fromAvatar],
                      forDocument: users.document(p.id).collection("friends").document(request.from))
        batch.setData(["name": p.name, "avatar": p.avatar],
                      forDocument: users.document(request.from).collection("friends").document(p.id))
        batch.updateData(["status": "accepted"], forDocument: db.collection("requests").document(request.id))
        try await batch.commit()
    }

    // MARK: - Desafio enviado

    /// Cria o desafio e devolve o id do documento do pedido.
    func sendChallenge(to friendId: String, matchId: String) async throws -> String {
        let p = Profile.shared
        let data: [String: Any] = [
            "type": "challenge", "status": "pending",
            "from": p.id, "fromName": p.name, "fromAvatar": p.avatar,
            "to": friendId, "matchId": matchId,
            "createdAt": Int64(Date().timeIntervalSince1970 * 1000),
            "sentAt": FieldValue.serverTimestamp()
        ]
        let id = "challenge_" + matchId
        try await db.collection("requests").document(id).setData(data)
        return id
    }

    func listenStatus(requestId: String, _ handler: @escaping (String?) -> Void) -> ListenerRegistration {
        db.collection("requests").document(requestId).addSnapshotListener { snap, _ in
            guard let snap = snap, snap.exists else { return }
            handler(snap.data()?["status"] as? String)
        }
    }

    // MARK: - Partida online

    func listenMatch(_ id: String, _ handler: @escaping ([String: Any]?, Error?) -> Void) -> ListenerRegistration {
        db.collection("matches").document(id).addSnapshotListener { snap, error in
            if let error = error { handler(nil, error); return }
            guard let snap = snap, snap.exists else { return }
            handler(snap.data(), nil)
        }
    }

    func writeMatch(_ id: String, _ data: [String: Any], onError: @escaping (Error) -> Void) {
        db.collection("matches").document(id).setData(data, merge: true) { error in
            if let error = error { onError(error) }
        }
    }
}
