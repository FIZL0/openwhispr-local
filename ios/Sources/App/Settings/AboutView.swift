import SwiftUI

struct AboutView: View {
  var body: some View {
    List {
      Section {
        LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")
        Link("Source code", destination: URL(string: "https://github.com/FIZL0/openwhispr-local")!)
      } footer: {
        Text("OpenWhispr Local is an unofficial fork of OpenWhispr's iPhone app. It is not affiliated with OpenWhispr / Gizmo Labs.")
      }
      Section {
        Text("The dictation keyboard's layout and dots and the look of the home screen come from Hex by Christopher Langton, under the MIT License.")
        Link("Hex on GitHub", destination: URL(string: "https://github.com/anomalyco/hex")!)
      } footer: {
        Text("OpenWhispr Local is not affiliated with Hex either.")
      }
      Section {
        Text("No account, no tracking, no ads. The app uses the network for two things only: downloading a model from Hugging Face when you tap Download, and reaching your own servers if you set one up.")
      } header: { Text("Privacy") }
      Section("Licenses") {
        NavigationLink("Notices") { LicenseView(title: "Notices", file: "NOTICE") }
        NavigationLink("Apache License 2.0") { LicenseView(title: "Apache License 2.0", file: "Apache-2.0") }
      }
    }
    .navigationTitle("About")
    .navigationBarTitleDisplayMode(.inline)
  }
}

/// A text file that build.sh puts in the app.
private struct LicenseView: View {
  let title: String
  let file: String

  var body: some View {
    ScrollView {
      Text(text).font(.footnote).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding()
    }
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
  }

  private var text: String {
    guard let url = Bundle.main.url(forResource: file, withExtension: "txt"),
      let text = try? String(contentsOf: url, encoding: .utf8)
    else { return "\(file).txt is missing from the app." }
    return text
  }
}
