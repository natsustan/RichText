//
//  _TextView_AppKit.swift
//  RichText
//
//  Created by Yanan Li on 2025/8/24.
//

#if canImport(AppKit)
import SwiftUI

struct _TextView_AppKit: NSViewRepresentable {
    var content: TextContent
    
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    
    func makeNSView(context: Context) -> InlineAttachmentTextView {
        let textView = InlineAttachmentTextView(
            usingTextLayoutManager: context.environment.usesTextLayoutManager
        )
        textView.drawsBackground = false
        textView.delegate = context.coordinator.self
        
        // Behavior
        textView.isEditable = false
        textView.usesAdaptiveColorMappingForDarkAppearance = true
        
        // Sizing
        textView.textContainerInset = .zero
        textView.setContentHuggingPriority(.required, for: .vertical)
        textView.isVerticallyResizable = false
        textView.isHorizontallyResizable = false
        if let textContainer = textView.textContainer {
            textContainer.widthTracksTextView = true
            textContainer.heightTracksTextView = false
            textContainer.lineFragmentPadding = .zero
        }
        
        return textView
    }
    
    func updateNSView(_ textView: InlineAttachmentTextView, context: Context) {
        context.coordinator.parent = self
        textView.openURL = context.environment.openURL

        let configuration = TextViewRenderConfiguration(context: context)
        TextAttributeConverter.mergeRenderConfigurationIntoTextView(
            textView,
            configuration: configuration
        )
        textView.applyAttributedStringPreservingAttachments(
            content.attributedString(configuration: configuration)
        )
    }
    
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: _TextView_AppKit

        init(_ parent: _TextView_AppKit) {
            self.parent = parent
        }

        // NSTextView opens clicked links through NSWorkspace, whatever their
        // scheme; route them through the environment's `openURL` instead.
        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            guard let textView = textView as? InlineAttachmentTextView,
                  let openURL = textView.openURL,
                  let url = Self.url(for: link)
            else { return false }
            openURL(url)
            return true
        }

        static func url(for link: Any) -> URL? {
            switch link {
            case let url as URL: url
            case let string as String: URL(string: string)
            default: nil
            }
        }
    }
}
#endif
