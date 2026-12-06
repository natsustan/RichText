#if canImport(AppKit)
import AppKit
import Testing
@testable import RichText

@MainActor
@Suite("Read-only cursor", .serialized)
struct ReadOnlyCursorTests {
    /// A short line, a blank gap of paragraph spacing, then a line with a link.
    private func makeTextView(textKit2: Bool) -> InlineAttachmentTextView {
        let textView = InlineAttachmentTextView(usingTextLayoutManager: textKit2)
        textView.isEditable = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.frame = NSRect(x: 0, y: 0, width: 400, height: 200)
        let style = NSMutableParagraphStyle()
        style.paragraphSpacing = 30
        let font = NSFont.systemFont(ofSize: 14)
        let text = NSMutableAttributedString(
            string: "Short line.\nSee docs here.",
            attributes: [.font: font, .paragraphStyle: style]
        )
        text.addAttribute(.link, value: URL(string: "https://example.com")!, range: NSRange(location: 16, length: 4))
        textView.textStorage?.setAttributedString(text)
        if let textLayoutManager = textView.textLayoutManager {
            textLayoutManager.ensureLayout(for: textLayoutManager.documentRange)
        } else if let layoutManager = textView.layoutManager, let container = textView.textContainer {
            layoutManager.ensureLayout(for: container)
        }
        return textView
    }

    @Test("Tells text and links from blank space under the pointer", arguments: [false, true])
    func cursorFollowsText(textKit2: Bool) {
        let textView = makeTextView(textKit2: textKit2)
        // The text view is flipped: y grows downward from the first line.
        let targets = [
            CGPoint(x: 10, y: 8), // over the first line's text
            CGPoint(x: 300, y: 8), // beside the short first line
            CGPoint(x: 10, y: 30), // in the paragraph spacing
            CGPoint(x: 5, y: 55), // over the second line's text
            CGPoint(x: 45, y: 55), // over the link
            CGPoint(x: 10, y: 150), // past the text
        ].map { textView.pointerTarget(at: $0) }
        #expect(targets == [.text, .blank, .blank, .text, .link, .blank])
    }
}
#endif
