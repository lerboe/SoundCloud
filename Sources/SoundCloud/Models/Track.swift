//
//  Track.swift
//  Nuage
//
//  Created by Laurin Brandner on 22.12.19.
//  Copyright © 2019 Laurin Brandner. All rights reserved.
//

import Foundation

public struct Track: SoundCloudIdentifiable, Encodable, Decodable {
    
    public var id: String
    public var urn: String { "soundcloud:tracks:\(id)" }
    public var title: String
    public var description: String?
    public var artworkURL: URL?
    public var waveformURL: URL
    public var streamURL: URL?
    public var permalinkURL: URL
    public var duration: Float
    public var playbackCount: Int
    public var likeCount: Int
    public var repostCount: Int
    public var commentCount: Int
    public var date: Date
    /// When the track was published, which can be later than `date`, e.g. for a private track made public.
    public var displayDate: Date
    public var user: User
    /// Whether a high quality (160 kbit/s) stream is available.
    public var isHD: Bool
    public var genre: String?
    /// Separated by spaces, tags containing spaces are quoted, e.g. `"deep house" techno`.
    public var tagList: String?
    
    /// The tags of `tagList`, without duplicates.
    public var tags: [String] {
        return Self.tags(from: tagList)
    }
    
    enum CodingKeys: String, CodingKey {
        case id
        case title
        case description
        case artworkURL = "artwork_url"
        case waveformURL = "waveform_url"
        case streamURL = "stream_url"
        case permalinkURL = "permalink_url"
        case media
        case duration
        case playbackCount = "playback_count"
        case likeCount = "likes_count"
        case repostCount = "reposts_count"
        case commentCount = "comment_count"
        case date = "created_at"
        case displayDate = "display_date"
        case user
        case isHD = "is_hd"
        case genre
        case tagList = "tag_list"
    }
    
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        // SoundCloud's API uses Int, Nuage encodes a String
        if let rawID = try? container.decode(Int.self, forKey: .id) {
            id = String(rawID)
        }
        else {
            id = try container.decode(String.self, forKey: .id)
        }
        title = try container.decode(String.self, forKey: .title)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        artworkURL = try container.decodeIfPresent(URL.self, forKey: .artworkURL)
        waveformURL = try container.decode(URL.self, forKey: .waveformURL)
        permalinkURL = try container.decode(URL.self, forKey: .permalinkURL)
        
        if container.contains(.media) {
            // API format: the stream is one of the transcodings, durations are in milliseconds
            let media = try container.decode([String: Any].self, forKey: .media)
            let transcodings = media["transcodings"] as? [[String: Any]] ?? []
            isHD = transcodings.contains { $0["preset"] as? String == "aac_160k" }
            if let file = audioFile(from: transcodings) {
                streamURL = (file["url"] as? String).flatMap(URL.init(string:))
                duration = Float(file["duration"] as? Int ?? 0)/1000
            }
            else {
                duration = 0
            }
        }
        else {
            // Format written by `encode(to:)`: the stream URL is stored directly, the duration is in seconds
            streamURL = try container.decodeIfPresent(URL.self, forKey: .streamURL)
            duration = try container.decode(Float.self, forKey: .duration)
            isHD = try container.decodeIfPresent(Bool.self, forKey: .isHD) ?? false
        }
        playbackCount = try container.decodeIfPresent(Int.self, forKey: .playbackCount) ?? 0
        likeCount = try container.decodeIfPresent(Int.self, forKey: .likeCount) ?? 0
        repostCount = try container.decodeIfPresent(Int.self, forKey: .repostCount) ?? 0
        commentCount = try container.decodeIfPresent(Int.self, forKey: .commentCount) ?? 0
        date = try container.decode(Date.self, forKey: .date)
        displayDate = try container.decodeIfPresent(Date.self, forKey: .displayDate) ?? date
        user = try container.decode(User.self, forKey: .user)
        genre = try container.decodeIfPresent(String.self, forKey: .genre)
        tagList = try container.decodeIfPresent(String.self, forKey: .tagList)
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(artworkURL, forKey: .artworkURL)
        try container.encode(waveformURL, forKey: .waveformURL)
        try container.encodeIfPresent(streamURL, forKey: .streamURL)
        try container.encode(permalinkURL, forKey: .permalinkURL)
        try container.encode(duration, forKey: .duration)
        try container.encode(playbackCount, forKey: .playbackCount)
        try container.encode(likeCount, forKey: .likeCount)
        try container.encode(repostCount, forKey: .repostCount)
        try container.encode(commentCount, forKey: .commentCount)
        try container.encode(date, forKey: .date)
        try container.encode(displayDate, forKey: .displayDate)
        try container.encode(isHD, forKey: .isHD)
        try container.encode(user, forKey: .user)
        try container.encodeIfPresent(genre, forKey: .genre)
        try container.encodeIfPresent(tagList, forKey: .tagList)
    }
    
    static func tags(from tagList: String?) -> [String] {
        var tags = [String]()
        // Every other part is quoted and thus a single tag, the others are separated by spaces
        for (idx, part) in (tagList ?? "").components(separatedBy: "\"").enumerated() {
            tags += idx.isMultiple(of: 2) ? part.split(separator: " ").map(String.init) : [part]
        }
        
        // Some tags are separated by commas instead, e.g. "retro,techno,hard dance"
        var seen = Set<String>()
        return tags
            .flatMap { $0.split(separator: ",") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }
    
}

private func audioFile(from transcodings: [[String: Any]]) -> [String: Any]? {
    func isFormatProgressive(from transcoding: [String: Any]) -> Bool {
        guard let format = transcoding["format"] as? [String: Any] else { return false }
        
        return format["protocol"] as? String == "progressive"
    }
    
    func quality(of transcoding: [String: Any]) -> String? {
        return transcoding["quality"] as? String
    }
    
    let hqFileProgressive = transcodings.first { quality(of: $0) == "hq" && isFormatProgressive(from: $0) }
    let sqFileProgressive = transcodings.first { quality(of: $0) == "sq" && isFormatProgressive(from: $0) }

    let hqFile = transcodings.first { quality(of: $0) == "hq" }
    let sqFile = transcodings.first { quality(of: $0) == "sq" }
    
    return hqFileProgressive ?? sqFileProgressive ?? hqFile ?? sqFile
}
