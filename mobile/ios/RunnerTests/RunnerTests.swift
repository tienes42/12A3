import XCTest

final class RunnerTests: XCTestCase {
  func testAppIdentity() {
    let bundle = Bundle.main
    XCTAssertEqual(bundle.bundleIdentifier, "com.tienes.lop12a3")
    XCTAssertEqual(bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "A3")
  }

  func testMediaPermissionsHaveExplanations() throws {
    for key in ["NSCameraUsageDescription", "NSPhotoLibraryUsageDescription", "NSMicrophoneUsageDescription"] {
      let text = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: key) as? String)
      XCTAssertFalse(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, key)
    }
  }
}
