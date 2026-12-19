//
//  BawiBrowserTests.swift
//  BawiBrowserTests
//
//  Created by Jae Seung Lee on 6/28/21.
//

import XCTest
import CoreData
@testable import BawiBrowser
@testable import MultipartKit
@testable import Persistence

class BawiBrowserTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testMultiPartFormWithImage() throws {
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
        let testBundle = Bundle(for: type(of: self))
        
        guard let ressourceURL = testBundle.url(forResource: "multipartFormWithImage", withExtension: nil) else {
            // file does not exist
            print("file does not exist")
            return
        }
        
        var bawiWriteForm: BawiWriteForm?
        do {
            let testData = try Data(contentsOf: ressourceURL)
            let boundary = "----WebKitFormBoundaryYAleMZtX2PlNDTBQ"
            bawiWriteForm = try FormDataDecoder().decode(BawiWriteForm.self, from: [UInt8](testData), boundary: boundary)
        } catch {
            print("Error while reading a file \(ressourceURL): \(error)")
        }
        
        XCTAssertNotNil(bawiWriteForm)
        XCTAssertEqual("1765", bawiWriteForm!.bid)
        XCTAssertEqual("145", bawiWriteForm!.p)
        XCTAssertEqual("0", bawiWriteForm!.img)
        XCTAssertEqual("디테일", bawiWriteForm!.title)
        
    }

    // Regression test for the SIGABRT in -[NSManagedObjectContext save:] when posting
    // comments: Persistence.save() used to touch the main-queue viewContext from the
    // actor executor. The scheme enables -com.apple.CoreData.ConcurrencyDebug 1, so a
    // confinement violation anywhere in this path traps immediately.
    @MainActor
    func testSaveCommentRespectsContextConfinement() async throws {
        let persistence = Persistence(name: BawiBrowserConstants.appName.rawValue,
                                      identifier: BawiBrowserConstants.iCloudIdentifier.rawValue,
                                      inMemory: true,
                                      isCloud: false)
        let persistenceHelper = PersistenceHelper(persistence: persistence)

        for id in 0..<10 {
            let dto = BawiCommentDTO(articleId: id,
                                     articleTitle: "title \(id)",
                                     boardId: id,
                                     boardTitle: "board",
                                     body: "comment body \(id)")
            try await persistenceHelper.save(comment: dto)
        }

        let fetchRequest = NSFetchRequest<Comment>(entityName: "Comment")
        let comments = persistenceHelper.perform(fetchRequest)
        XCTAssertEqual(comments.count, 10)
    }

    func testPerformanceExample() throws {
        // This is an example of a performance test case.
        self.measure {
            // Put the code you want to measure the time of here.
        }
    }

    
    // MARK: - beta.bawi.org URL and form parsing
    
    func testArticleIdFromOldReadURL() {
        let url = URL(string: "https://www.bawi.org/board/read.cgi?bid=1392&aid=1799233&p=70")!
        XCTAssertEqual(BawiBrowserConstants.articleId(from: url), 1799233)
    }
    
    func testArticleIdFromBetaPathURL() {
        let url = URL(string: "https://beta.bawi.org/board/1392/1799233?p=70")!
        XCTAssertEqual(BawiBrowserConstants.articleId(from: url), 1799233)
    }
    
    func testArticleIdIsNilForNonArticlePages() {
        XCTAssertNil(BawiBrowserConstants.articleId(from: URL(string: "https://beta.bawi.org/board/1765")!))
        XCTAssertNil(BawiBrowserConstants.articleId(from: URL(string: "https://beta.bawi.org/board/write.cgi?bid=1765")!))
        XCTAssertNil(BawiBrowserConstants.articleId(from: URL(string: "https://beta.bawi.org/main/note.cgi?chat=galley")!))
    }
    
    func testSiteURLUsesConfiguredHost() {
        XCTAssertEqual(BawiBrowserConstants.siteURL("main/login.cgi").absoluteString,
                       "https://\(BawiBrowserConstants.host.rawValue)/main/login.cgi")
    }
    
    func testDecodeFormBodyToleratesEmptyAndRepeatedFields() {
        let fields = BawiBrowserViewModel.decodeFormBody("csrfmiddlewaretoken=abc&url=..%2Fmain%2Findex.cgi&id=&passwd=a%2Bb+c&flag&id=me")
        XCTAssertEqual(fields["url"], "../main/index.cgi")
        XCTAssertEqual(fields["passwd"], "a+b c")
        XCTAssertEqual(fields["flag"], "")
        XCTAssertEqual(fields["id"], "me")
    }
}
