//
//  BawiBrowserConstants.swift
//  BawiBrowser
//
//  Created by Jae Seung Lee on 6/13/22.
//

import Foundation

enum BawiBrowserConstants: String {
    case appName = "BawiBrowser"
    case iCloudIdentifier = "iCloud.com.resonance.jlee.BawiBrowser"
    case domainIdentifier = "com.resonance.jlee.BawiBrowser"
    case noteIndexName = "bawibrowser-note-index"
    case commentIndexName = "bawibrowser-comment-index"
    case articleIndexName = "bawibrowser-article-index"
    case indexName = "bawibrowser-index"
    case host = "beta.bawi.org"
    
    /// An https URL on the Bawi host, e.g. `siteURL("main/login.cgi")`.
    static func siteURL(_ path: String) -> URL {
        URL(string: "https://\(host.rawValue)/\(path)")!
    }
    
    /// The article id in a Bawi article URL: the `aid` query item of the old
    /// `read.cgi?bid=…&aid=…` form, or the last path component of the
    /// `/board/<bid>/<aid>` form used by beta.bawi.org.
    static func articleId(from url: URL) -> Int? {
        let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if let aid = components?.queryItems?.first(where: { $0.name == "aid" })?.value, let id = Int(aid) {
            return id
        }
        let path = url.pathComponents // ["/", "board", "<bid>", "<aid>"]
        if path.count == 4, ["board", "x", "xboard"].contains(path[1]), Int(path[2]) != nil {
            return Int(path[3])
        }
        return nil
    }
}
