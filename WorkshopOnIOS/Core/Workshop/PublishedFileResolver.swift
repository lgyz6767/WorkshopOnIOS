import Foundation

public final class PublishedFileResolver: @unchecked Sendable {
    public static let communityFileType: Int = 0
    public static let collectionFileType: Int = 2
    public static let supportedFileTypes: Set<Int> = [0, 3, 5, 10, 11, 12]

    private let http: HTTPClient
    private let language: String?

    public init(http: HTTPClient = HTTPClient(), language: String? = "schinese") {
        self.http = http
        self.language = language
    }

    public func details(appId: UInt32, publishedFileIds: [UInt64]) async throws -> [PublishedFileDetails] {
        guard !publishedFileIds.isEmpty else { return [] }
        guard let url = URL(string: "https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/") else {
            throw WorkshopError.download("GetPublishedFileDetails 地址非法")
        }
        var fields: [(String, String)] = [
            ("itemcount", String(publishedFileIds.count)),
            ("appid", String(appId)),
            ("includechildren", "true"),
        ]
        for (index, id) in publishedFileIds.enumerated() {
            fields.append(("publishedfileids[\(index)]", String(id)))
        }
        if let language, !language.isEmpty {
            fields.append(("language", language))
        }

        let data = try await http.postForm(url, fields: fields)
        return try Self.parseDetails(data)
    }

    public func resolve(appId: UInt32, publishedFileId: UInt64) async throws -> PublishedFileDetails {
        let list = try await details(appId: appId, publishedFileIds: [publishedFileId])
        guard let details = list.first else {
            throw WorkshopError.download("Steam 未返回工坊条目详情")
        }
        return details
    }

    public static func resolvedItem(from details: PublishedFileDetails, fallbackAppId: UInt32) throws -> ResolvedWorkshopItem {
        let fileType = details.fileType
        if fileType == collectionFileType {
            throw WorkshopError.collectionNotSupported
        }
        guard supportedFileTypes.contains(fileType) else {
            throw WorkshopError.unsupportedFileType(fileType)
        }
        let title = details.title.isEmpty ? "Workshop \(details.publishedFileId)" : details.title
        let fileName = (details.fileName as NSString).lastPathComponent
        if let fileURL = details.fileURL, !fileURL.isEmpty {
            return .directURL(
                fileName: fileName.isEmpty ? "\(details.publishedFileId).bin" : fileName,
                fileURL: fileURL,
                size: details.fileSize > 0 ? details.fileSize : nil,
                title: title
            )
        }
        if details.hcontentFile > 0 {
            let depot = details.consumerAppId > 0 ? details.consumerAppId : fallbackAppId
            return .ugc(manifestId: details.hcontentFile, depotId: depot, title: title)
        }
        throw WorkshopError.download("无法解析工坊条目的 file_url 或 hcontent_file")
    }

    public static func parseDetails(_ data: Data) throws -> [PublishedFileDetails] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let response = root["response"] as? [String: Any],
              let rawList = response["publishedfiledetails"] as? [[String: Any]] else {
            throw WorkshopError.download("工坊详情响应格式异常")
        }

        return rawList.map { item in
            PublishedFileDetails(
                publishedFileId: UInt64(intValue(item["publishedfileid"])),
                appId: UInt32(intValue(item["consumer_app_id"])),
                title: stringValue(item["title"]),
                description: stringValue(item["description"]),
                previewUrl: stringValue(item["preview_url"]),
                fileName: stringValue(item["filename"]),
                fileURL: stringValue(item["file_url"]).nonEmpty,
                fileSize: intValue(item["file_size"]),
                fileType: Int(intValue(item["file_type"])),
                hcontentFile: UInt64(intValue(item["hcontent_file"])),
                consumerAppId: UInt32(intValue(item["consumer_app_id"])),
                creator: UInt64(intValue(item["creator"])),
                timeCreated: intValue(item["time_created"]),
                timeUpdated: intValue(item["time_updated"]),
                subscriptions: Int(intValue(item["subscriptions"])),
                lifetimeSubscriptions: Int(intValue(item["lifetime_subscriptions"])),
                views: Int(intValue(item["views"])),
                favorited: Int(intValue(item["favorited"]))
            )
        }
    }

    static func stringValue(_ any: Any?) -> String {
        switch any {
        case let value as String: return value
        case let value as NSNumber: return value.stringValue
        default: return ""
        }
    }

    /// Steam EPublishedFileLanguage：0=en, 6=schinese, 5=tchinese, 7=japanese
    static func languageCode(_ tag: String) -> Int32? {
        switch tag {
        case "english": return 0
        case "schinese": return 6
        case "tchinese": return 5
        case "japanese": return 7
        default: return nil
        }
    }

    static func intValue(_ any: Any?) -> Int64 {
        switch any {
        case let value as NSNumber: return value.int64Value
        case let value as String: return Int64(value) ?? 0
        default: return 0
        }
    }

    static func doubleValue(_ any: Any?) -> Double {
        switch any {
        case let value as NSNumber: return value.doubleValue
        case let value as String: return Double(value) ?? 0
        default: return 0
        }
    }
}

extension PublishedFileResolver {
    /// Fetches item details over the CM connection instead of the WebAPI.
    /// `api.steampowered.com` is frequently blocked on mainland networks, while
    /// the CM service method works with the same anonymous session used for
    /// downloading.
    public func detailsViaCM(
        session: SteamCMSession,
        appId: UInt32,
        publishedFileIds: [UInt64]
    ) async throws -> [PublishedFileDetails] {
        guard !publishedFileIds.isEmpty else { return [] }
        var request = ProtoWriter()
        for id in publishedFileIds {
            request.putFixed64(id, field: 1)
        }
        request.putBool(true, field: 4)
        request.putInt32(0, field: 12)
        request.putUInt32(appId, field: 14)

        let response = try await session.callService(
            method: "PublishedFile.GetDetails#1",
            request: request.data,
            timeout: 30
        )
        let items = response.repeatedMessages(1)
        guard !items.isEmpty else {
            throw WorkshopError.download("Steam 未返回工坊条目详情")
        }
        return items.map { item in
            PublishedFileDetails(
                publishedFileId: item.uint64(2),
                appId: item.uint32(4),
                title: item.string(16),
                description: item.string(17),
                previewUrl: item.string(11),
                fileName: item.string(7),
                fileURL: item.has(10) ? item.string(10) : nil,
                fileSize: Int64(bitPattern: item.uint64(8)),
                fileType: Int(item.uint32(34)),
                hcontentFile: item.uint64(14),
                consumerAppId: item.uint32(5),
                creator: item.uint64(3),
                timeCreated: Int64(item.uint32(19)),
                timeUpdated: Int64(item.uint32(20)),
                subscriptions: Int(item.uint32(36)),
                lifetimeSubscriptions: Int(item.uint32(39)),
                views: Int(item.uint32(42)),
                favorited: Int(item.uint32(37))
            )
        }
    }
}

extension PublishedFileResolver {
    /// WebAPI 版本的工坊列表，用于 CM 不可用时兜底（与 CM 方法参数一一对应）。
    public func queryFilesViaWeb(
        appId: UInt32,
        page: UInt32 = 1,
        perPage: UInt32 = 30,
        searchText: String? = nil,
        queryType: UInt32 = 1,
        days: UInt32 = 0
    ) async throws -> [PublishedFileDetails] {
        guard let url = URL(string: "https://api.steampowered.com/IPublishedFileService/QueryFiles/v1/") else {
            throw WorkshopError.download("QueryFiles 地址非法")
        }
        var fields: [(String, String)] = [
            ("query_type", String(queryType)),
            ("page", String(page)),
            ("numperpage", String(perPage)),
            ("creator_appid", String(appId)),
            ("appid", String(appId)),
            ("return_details", "true"),
            ("return_short_description", "true"),
        ]
        if let searchText, !searchText.isEmpty {
            fields.append(("search_text", searchText))
        }
        if days > 0 {
            fields.append(("days", String(days)))
        }
        if let language, !language.isEmpty {
            fields.append(("language", language))
        }

        let data = try await http.postForm(url, fields: fields)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let response = root["response"] as? [String: Any],
              let rawList = response["publishedfiledetails"] as? [[String: Any]] else {
            throw WorkshopError.download("工坊列表响应格式异常")
        }
        return rawList.map { item in
            PublishedFileDetails(
                publishedFileId: UInt64(PublishedFileResolver.intValue(item["publishedfileid"])),
                appId: UInt32(PublishedFileResolver.intValue(item["consumer_app_id"])),
                title: (item["title"] as? String) ?? "",
                description: (item["short_description"] as? String) ?? (item["description"] as? String) ?? "",
                previewUrl: (item["preview_url"] as? String) ?? "",
                fileName: (item["filename"] as? String) ?? "",
                fileURL: item["file_url"] as? String,
                fileSize: Int64(PublishedFileResolver.intValue(item["file_size"])),
                fileType: Int(PublishedFileResolver.intValue(item["file_type"])),
                hcontentFile: UInt64(PublishedFileResolver.intValue(item["hcontent_file"])),
                consumerAppId: UInt32(PublishedFileResolver.intValue(item["consumer_app_id"])),
                creator: UInt64(PublishedFileResolver.intValue(item["creator"])),
                timeCreated: Int64(PublishedFileResolver.intValue(item["time_created"])),
                timeUpdated: Int64(PublishedFileResolver.intValue(item["time_updated"])),
                subscriptions: Int(PublishedFileResolver.intValue(item["subscriptions"])),
                lifetimeSubscriptions: Int(PublishedFileResolver.intValue(item["lifetime_subscriptions"])),
                views: Int(PublishedFileResolver.intValue(item["views"])),
                favorited: Int(PublishedFileResolver.intValue(item["favorited"]))
            )
        }
    }
}

extension PublishedFileResolver {
    /// Browses a game's workshop through the CM (`PublishedFile.QueryFiles`).
    public func queryFilesViaCM(
        session: SteamCMSession,
        appId: UInt32,
        page: UInt32 = 1,
        perPage: UInt32 = 30,
        searchText: String? = nil,
        queryType: UInt32 = 1,
        days: UInt32 = 0
    ) async throws -> [PublishedFileDetails] {
        var request = ProtoWriter()
        request.putUInt32(queryType, field: 1)
        request.putUInt32(page, field: 2)
        request.putUInt32(perPage, field: 3)
        request.putUInt32(appId, field: 4) // creator_appid
        request.putUInt32(appId, field: 5)
        if let searchText, !searchText.isEmpty {
            request.putString(searchText, field: 11)
        }
        if days > 0 {
            request.putUInt32(days, field: 14)
        }
        if let language, let code = Self.languageCode(language) {
            request.putInt32(code, field: 33)
        }
        request.putBool(true, field: 37) // return_details
        request.putBool(true, field: 22) // return_short_description
        let response = try await session.callService(
            method: "PublishedFile.QueryFiles#1",
            request: request.data,
            timeout: 30
        )
        return response.repeatedMessages(2).map { item in
            PublishedFileDetails(
                publishedFileId: item.uint64(2),
                appId: item.uint32(4),
                title: item.string(16),
                description: item.string(17),
                previewUrl: item.string(11),
                fileName: item.string(7),
                fileURL: item.has(10) ? item.string(10) : nil,
                fileSize: Int64(bitPattern: item.uint64(8)),
                fileType: Int(item.uint32(34)),
                hcontentFile: item.uint64(14),
                consumerAppId: item.uint32(5),
                creator: item.uint64(3),
                timeCreated: Int64(item.uint32(19)),
                timeUpdated: Int64(item.uint32(20)),
                subscriptions: Int(item.uint32(36)),
                lifetimeSubscriptions: Int(item.uint32(39)),
                views: Int(item.uint32(42)),
                favorited: Int(item.uint32(37))
            )
        }
    }
}
