import Foundation
// sources: Sources/App/Session/ReturnTarget.swift

// Takes cases from OpenWhispr, openwhispr-mobile/modules/app-group-storage/tests/ReturnTargetResolverTests.swift, commit
// 41454d8. MIT License, Copyright (c) 2026 Gizmo Labs Inc. (see NOTICE).

@main
struct ReturnTargetTests {
  static func main() async {
    await Harness.test("a known app is found, however its bundle ID is written") {
      expectEqual(HostAppCatalog.lookup("com.apple.mobilenotes")?.name, "Notes")
      expectEqual(HostAppCatalog.lookup(" COM.TINYSPECK.CHATLYIO\n")?.name, "Slack")
      expectEqual(HostAppCatalog.lookup("com.example.unknown"), nil)
      expectEqual(HostAppCatalog.lookup(" "), nil)
      expectEqual(HostAppCatalog.lookup(nil), nil)
    }
    await Harness.test("every app has a link and a name") {
      for (bundle, app) in HostAppCatalog.entries {
        expect(URL(string: app.returnUrl)?.scheme?.isEmpty == false && !app.name.isEmpty, "a link and a name for \(bundle)")
      }
    }
    await Harness.test("the app itself is never the one to go back to") {
      let app = "com.ryha.openwhisprlocal"
      for (bundle, own, want) in [
        (app, app, true), ("COM.RYHA.OpenWhisprLocal.keyboard", app, true), ("com.ryha.openwhisprlocalx", app, false),
        ("com.apple.MobileSMS", app, false), ("com.apple.MobileSMS", "", false),
      ] {
        expectEqual(HostAppCatalog.isContainingApp(bundle, appBundle: own), want)
      }
    }
    Harness.finish("ReturnTargetTests")
  }
}
