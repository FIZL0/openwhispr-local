import sys,json
S=sys.argv[1]; sys.argv=["",S]
exec(open(S+"/variants5.py").read().rsplit("json.dump",1)[0])
turns=ex4[:]
turns.insert(1,["dear Sam comma new line thank you for the book period","Dear Sam,\nThank you for the book."])
sysm=nolist.replace("- Otherwise keep","- Marks said as commands (\"comma\", \"period\", \"new line\") become the mark or the break.\n- Otherwise keep")
q=lambda s: json.dumps(s,ensure_ascii=False)
out='''/// What Apple's model is asked in the dictation keyboard while the person has no prompt of their own. It follows solved
/// examples far better than rules: with the general prompt it kept both versions of most self-corrections
/// (docs/research/self-corrections.md). No sentence here may be in docs/research/self-corrections.tsv.
enum KeyboardPrompt {
  /// A transcript and its cleaned text, given to the model as an earlier request and its reply.
  struct Example: Equatable, Sendable {
    let said: String
    let cleaned: String
    init(_ said: String, _ cleaned: String) { (self.said, self.cleaned) = (said, cleaned) }
  }

  static let system = """
'''+"\n".join("    "+l if l else "" for l in sysm.split("\n"))+'''
    """

  /// Corrections and texts where nothing goes, by turns: with more of either the model does that one too often.
  static let examples = [
'''+"".join(f"    Example(\n      {q(a)},\n      {q(b)}),\n" for a,b in turns)+'''  ]
}
'''
open("ios/Sources/Keyboard/KeyboardPrompt.swift","w").write(out)
