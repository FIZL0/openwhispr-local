import SwiftUI

struct PromptView: View {
  @ObservedObject private var form = SettingsForm.shared
  @ViewState private var asking = false
  @FocusState private var editing: Bool

  var body: some View {
    SettingsPageScaffold(title: "Cleanup prompt") {
      SettingsCard {
        TextEditor(text: form.binding(\.cleanupPrompt))
          .font(.footnote.monospaced())
          .foregroundStyle(AppColors.text)
          .scrollContentBackground(.hidden)
          .frame(height: 340)
          .focused($editing)
          .accessibilityLabel("Cleanup prompt")
          .accessibilityIdentifier("promptEditor")
          .padding(.horizontal, 11)
          .padding(.vertical, 8)
      }
      CardNote("This is OpenWhispr's prompt, for a model on your own server. Text Edit on this iPhone, and Apple's model in the dictation keyboard, each get a prompt made for them until you change this one. Your own prompt then goes to all of them, and Text Edit usually does worse with it.")
      SettingsCard {
        Button { asking = true } label: { SettingsActionLabel(title: "Reset to default", isDestructive: true) }
          .buttonStyle(.plain)
          .disabled(form.settings.customCleanupPrompt == nil)
          .confirmationDialog("Throw away your own prompt?", isPresented: $asking, titleVisibility: .visible) {
            Button("Reset to default", role: .destructive) {
              editing = false
              form.settings.resetCleanupPrompt()
              form.refresh()
            }
          }
      }
    }
    .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false } } }
  }
}
