import Foundation

struct ArtistRef: Codable, Hashable, Identifiable {
    let id: Int
    let name: String

    init(id: Int, name: String) {
        self.id = id
        self.name = name
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(Int.self, forKey: .id)) ?? 0
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
    }
}

struct AlbumRef: Codable, Hashable, Identifiable {
    let id: Int
    let name: String
    let picUrl: String?

    init(id: Int, name: String, picUrl: String?) {
        self.id = id
        self.name = name
        self.picUrl = picUrl
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(Int.self, forKey: .id)) ?? 0
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        picUrl = try? c.decode(String.self, forKey: .picUrl)
    }
}

/// The platform a track's metadata came from. Raw values are the LX source
/// ids, so `platform.rawValue` can be handed to an LX script unchanged.
enum TrackPlatform: String, Codable, Hashable, CaseIterable {
    case netease = "wy"
    case kuwo = "kw"
    case kugou = "kg"
    case qq = "tx"
    case migu = "mg"
    /// An audio file the user imported from the Files app. Never an LX
    /// source id: local tracks play straight from the container and
    /// must not enter any network resolution chain.
    case local = "local"

    var displayName: String {
        switch self {
        case .netease: return String(localized: "网易云")
        case .kuwo: return String(localized: "酷我")
        case .kugou: return String(localized: "酷狗")
        case .qq: return String(localized: "QQ音乐")
        case .migu: return String(localized: "咪咕")
        case .local: return String(localized: "本地")
        }
    }
}

/// A unified track model that decodes both the "v3" song shape (`ar`/`al`/`dt`)
/// and the legacy shape (`artists`/`album`/`duration`).
struct Track: Codable, Hashable, Identifiable {
    let id: Int
    let name: String
    let artists: [ArtistRef]
    let album: AlbumRef
    let durationMS: Int
    let alias: [String]
    let transNames: [String]
    let fee: Int
    let mvID: Int
    let trackNo: Int
    let disc: String?
    let noCopyright: Bool
    /// Cloud-disk song marker (`pc` field present).
    let isCloud: Bool
    /// Some endpoints (cloudsearch, FM) embed the privilege in the track itself.
    let embeddedPrivilege: TrackPrivilege?
    /// Origin platform; `.netease` for everything the NetEase API returns.
    let platform: TrackPlatform
    /// The platform-native song id in string form (Kuwo rid, Kugou hash,
    /// QQ songmid, Migu copyrightId). Nil for NetEase tracks, whose `id`
    /// is already the native id.
    let platformID: String?
    /// Secondary platform id some LX sources need alongside the main one
    /// (QQ Music's `strMediaMid`). Nil elsewhere.
    let platformExtraID: String?
    /// Whether the origin platform marks this track as paid playback
    /// (QQ search's `pay.pay_play == 1`, KuGou's `privilege > 0`). Nil
    /// when the metadata carried no pay information. Native resolvers
    /// skip a known-paid track without a network round trip; an unknown
    /// flag still ends at the platform's own refusal.
    let platformPaid: Bool?

    /// True for a user-imported local file (see `LocalUploadStore`).
    var isLocalUpload: Bool { platform == .local }

    var artistNames: String { artists.map(\.name).joined(separator: " / ") }
    var duration: TimeInterval { TimeInterval(durationMS) / 1000 }
    var subtitle: String? { transNames.first ?? alias.first }

    private enum CodingKeys: String, CodingKey {
        case id, name
        case ar, artists
        case al, album
        case dt, duration
        case alia, alias
        case tns, fee, mv, no, cd, noCopyrightRcmd, pc, privilege
        case platform, platformID, platformExtraID, platformPaid
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        name = (try? c.decode(String.self, forKey: .name)) ?? ""
        artists = (try? c.decode([ArtistRef].self, forKey: .ar))
            ?? (try? c.decode([ArtistRef].self, forKey: .artists)) ?? []
        album = (try? c.decode(AlbumRef.self, forKey: .al))
            ?? (try? c.decode(AlbumRef.self, forKey: .album))
            ?? AlbumRef(id: 0, name: "", picUrl: nil)
        durationMS = (try? c.decode(Int.self, forKey: .dt))
            ?? (try? c.decode(Int.self, forKey: .duration)) ?? 0
        alias = (try? c.decode([String].self, forKey: .alia))
            ?? (try? c.decode([String].self, forKey: .alias)) ?? []
        transNames = (try? c.decode([String].self, forKey: .tns)) ?? []
        fee = (try? c.decode(Int.self, forKey: .fee)) ?? 0
        mvID = (try? c.decode(Int.self, forKey: .mv)) ?? 0
        trackNo = (try? c.decode(Int.self, forKey: .no)) ?? 0
        disc = try? c.decode(String.self, forKey: .cd)
        noCopyright = c.contains(.noCopyrightRcmd)
            && (try? c.decodeNil(forKey: .noCopyrightRcmd)) == false
        isCloud = c.contains(.pc) && (try? c.decodeNil(forKey: .pc)) == false
        embeddedPrivilege = try? c.decode(TrackPrivilege.self, forKey: .privilege)
        platform = (try? c.decode(TrackPlatform.self, forKey: .platform)) ?? .netease
        platformID = try? c.decode(String.self, forKey: .platformID)
        platformExtraID = try? c.decode(String.self, forKey: .platformExtraID)
        platformPaid = try? c.decode(Bool.self, forKey: .platformPaid)
    }

    init(
        id: Int,
        name: String,
        artists: [ArtistRef],
        album: AlbumRef,
        durationMS: Int,
        alias: [String] = [],
        transNames: [String] = [],
        fee: Int = 0,
        mvID: Int = 0,
        trackNo: Int = 0,
        disc: String? = nil,
        noCopyright: Bool = false,
        isCloud: Bool = false,
        embeddedPrivilege: TrackPrivilege? = nil,
        platform: TrackPlatform = .netease,
        platformID: String? = nil,
        platformExtraID: String? = nil,
        platformPaid: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.artists = artists
        self.album = album
        self.durationMS = durationMS
        self.alias = alias
        self.transNames = transNames
        self.fee = fee
        self.mvID = mvID
        self.trackNo = trackNo
        self.disc = disc
        self.noCopyright = noCopyright
        self.isCloud = isCloud
        self.embeddedPrivilege = embeddedPrivilege
        self.platform = platform
        self.platformID = platformID
        self.platformExtraID = platformExtraID
        self.platformPaid = platformPaid
    }

    /// Stable app-local id for a non-NetEase track: an FNV-1a hash of the
    /// platform id, forced negative so it can never collide with a real
    /// NetEase id (or with local playlist ids, which count down from -1 in
    /// a range hashes are vanishingly unlikely to reach).
    static func foreignID(platform: TrackPlatform, platformID: String) -> Int {
        var hash: UInt32 = 2_166_136_261
        for byte in "\(platform.rawValue):\(platformID)".utf8 {
            hash ^= UInt32(byte)
            hash &*= 16_777_619
        }
        return -(Int(hash % 2_000_000_000) + 1_000_000)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(artists, forKey: .ar)
        try c.encode(album, forKey: .al)
        try c.encode(durationMS, forKey: .dt)
        try c.encode(alias, forKey: .alia)
        try c.encode(transNames, forKey: .tns)
        try c.encode(fee, forKey: .fee)
        try c.encode(mvID, forKey: .mv)
        try c.encode(trackNo, forKey: .no)
        try c.encodeIfPresent(disc, forKey: .cd)
        if isCloud { try c.encode([String: String](), forKey: .pc) }
        if noCopyright { try c.encode([String: String](), forKey: .noCopyrightRcmd) }
        try c.encodeIfPresent(embeddedPrivilege, forKey: .privilege)
        if platform != .netease { try c.encode(platform, forKey: .platform) }
        try c.encodeIfPresent(platformID, forKey: .platformID)
        try c.encodeIfPresent(platformExtraID, forKey: .platformExtraID)
        try c.encodeIfPresent(platformPaid, forKey: .platformPaid)
    }
}

/// Playability flags per track, returned in parallel `privileges` arrays.
struct TrackPrivilege: Codable, Hashable {
    let id: Int
    let fee: Int?
    let pl: Int?
    let st: Int?
    let cs: Bool?
    let maxbr: Int?
}

enum TrackPlayability: Hashable {
    case playable
    case vipOnly
    case paidAlbum
    case noCopyright
    case delisted

    var reason: String? {
        switch self {
        case .playable: return nil
        case .vipOnly: return String(localized: "VIP 专属")
        case .paidAlbum: return String(localized: "付费专辑")
        case .noCopyright: return String(localized: "无版权")
        case .delisted: return String(localized: "已下架")
        }
    }
}

extension Track {
    /// Mirrors YesPlayMusic's `isTrackPlayable` decision chain,
    /// with the VIP check widened to cover 黑胶 SVIP (vipType 110 etc).
    func playability(privilege: TrackPrivilege?, isLoggedIn: Bool, vipType: Int) -> TrackPlayability {
        let privilege = privilege ?? embeddedPrivilege
        if let pl = privilege?.pl, pl > 0 { return .playable }
        if isLoggedIn, privilege?.cs == true { return .playable }
        let effectiveFee = privilege?.fee ?? fee
        if effectiveFee == 1 {
            return vipType > 0 ? .playable : .vipOnly
        }
        if effectiveFee == 4 { return .paidAlbum }
        if noCopyright { return .noCopyright }
        if let st = privilege?.st, st < 0, isLoggedIn { return .delisted }
        return .playable
    }
}

extension Array where Element == Track {
    @discardableResult
    mutating func replaceRecommendation(_ rejected: Track, with replacement: Track) -> Bool {
        guard let index = firstIndex(where: { $0.id == rejected.id }),
              replacement.id != rejected.id,
              !contains(where: { $0.id == replacement.id }) else { return false }
        self[index] = replacement
        return true
    }
}
