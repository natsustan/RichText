//
//  InlineAttachmentTextView+AppKit.swift
//  RichText
//
//  Created by Yanan Li on 2026/6/20.
//

#if canImport(AppKit)

import AppKit

extension InlineAttachmentTextView {
    
    var textContainerOffset: CGPoint {
        textContainerOrigin
    }
    
    override func layout() {
        super.layout()
        if let cachedContentHeightWidth,
           cachedContentHeightWidth != bounds.width {
            cachedContentHeight = nil
            invalidateIntrinsicContentSize()
        }
        updateInlineAttachmentViews()
    }
    
    override var intrinsicContentSize: CGSize {
        CGSize(width: PlatformView.noIntrinsicMetric, height: _measuredContentHeight)
    }
    
    private var _measuredContentHeight: CGFloat {
        if let cachedContentHeight,
           cachedContentHeightWidth == bounds.width {
            return cachedContentHeight
        }
        
        if let textLayoutManager {
            textLayoutManager.ensureLayout(for: textLayoutManager.documentRange)
            
            var maximumY: CGFloat = 0
            textLayoutManager.enumerateTextSegments(
                in: textLayoutManager.documentRange,
                type: .standard,
                options: [.rangeNotRequired]
            ) { _, segmentFrame, _, _ in
                maximumY = max(maximumY, segmentFrame.maxY)
                return true
            }
            
            let measuredContentHeight = ceil(maximumY + textContainerOffset.y)
            cachedContentHeight = measuredContentHeight
            cachedContentHeightWidth = bounds.width
            return measuredContentHeight
        }
        
        if let layoutManager = _layoutManager,
           let textContainer = _textContainer {
            layoutManager.ensureLayout(for: textContainer)
            let measuredContentHeight = ceil(
                layoutManager.usedRect(for: textContainer).maxY
                + textContainerOffset.y
            )
            cachedContentHeight = measuredContentHeight
            cachedContentHeightWidth = bounds.width
            return measuredContentHeight
        }
        
        return bounds.height
    }
    
    // A read-only text view kept its selection after another view took focus,
    // so a selection could linger in one text view while the user selected in
    // the next. Let the selection go with focus, as SwiftUI's Text does.
    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        let selection = selectedRange()
        if resigned, !isEditable, selection.length > 0 {
            setSelectedRange(NSRange(location: selection.location, length: 0))
        }
        return resigned
    }

    // A read-only text view showed the I-beam over its whole frame: beside
    // short lines, between paragraphs, and over hosted views. It now shows the
    // I-beam only over text, a pointing hand over links, and the arrow
    // elsewhere, as a web page does.
    override func resetCursorRects() {
        if isEditable { super.resetCursorRects() }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let cursorTrackingArea { removeTrackingArea(cursorTrackingArea) }
        cursorTrackingArea = nil
        guard !isEditable else { return }
        let area = NSTrackingArea(
            rect: .zero,
            options: [.mouseMoved, .cursorUpdate, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        cursorTrackingArea = area
    }

    override func cursorUpdate(with event: NSEvent) {
        guard !isEditable else { return super.cursorUpdate(with: event) }
        updateReadOnlyCursor(for: event)
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        if !isEditable { updateReadOnlyCursor(for: event) }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        cursorIsOverHostedView = false
    }

    private func updateReadOnlyCursor(for event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        // A hosted view sets its own cursor; set the arrow once on the way in
        // so the I-beam does not linger over it.
        if let superview, let hit = hitTest(convert(point, to: superview)), hit !== self {
            if !cursorIsOverHostedView { NSCursor.arrow.set() }
            cursorIsOverHostedView = true
            return
        }
        cursorIsOverHostedView = false
        switch pointerTarget(at: point) {
        case .text: NSCursor.iBeam.set()
        case .link: NSCursor.pointingHand.set()
        case .blank: NSCursor.arrow.set()
        }
    }

    enum PointerTarget: Equatable {
        case text, link, blank
    }

    /// What lies under a point in the view's coordinates, for its cursor.
    func pointerTarget(at point: CGPoint) -> PointerTarget {
        guard let index = characterIndexUnderPointer(at: point) else { return .blank }
        if textStorage?.attribute(.link, at: index, effectiveRange: nil) != nil {
            return .link
        }
        return .text
    }

    /// The index of the character drawn under a point, or nil when the point
    /// is over blank space: beyond a line's end, between paragraphs, or past
    /// the text.
    private func characterIndexUnderPointer(at point: CGPoint) -> Int? {
        let origin = textContainerOrigin
        let location = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        // Asking a TextKit 2 view for its layout manager switches it to
        // TextKit 1, so check for TextKit 2 first.
        guard let textLayoutManager else {
            guard let layoutManager = _layoutManager, let textContainer = _textContainer else { return nil }
            return characterIndexUnderPointer(at: location, layoutManager: layoutManager, textContainer: textContainer)
        }
        guard let contentManager = textLayoutManager.textContentManager else { return nil }
        guard let fragment = textLayoutManager.textLayoutFragment(for: location) else { return nil }
        let frame = fragment.layoutFragmentFrame
        let lines = fragment.textLineFragments
        for (index, line) in lines.enumerated() {
            let bounds = line.typographicBounds.offsetBy(dx: frame.minX, dy: frame.minY)
            // A line's band runs down to the next line, so the pointer does not
            // flicker to the arrow in the line spacing inside a paragraph.
            let bottom = index + 1 < lines.count
                ? lines[index + 1].typographicBounds.minY + frame.minY
                : bounds.maxY
            guard location.y >= bounds.minY, location.y < bottom else { continue }
            let pointInLine = CGPoint(x: location.x - frame.minX, y: line.typographicBounds.midY)
            let lineWidth = line.locationForCharacter(at: line.characterRange.upperBound).x
            guard location.x >= bounds.minX, location.x - frame.minX <= lineWidth else { return nil }
            let characterIndex = line.characterIndex(for: pointInLine)
            guard characterIndex != NSNotFound else { return nil }
            // The line's index counts from the start of its paragraph.
            guard let elementStart = fragment.textElement?.elementRange?.location else { return nil }
            let documentIndex = contentManager.offset(
                from: contentManager.documentRange.location,
                to: elementStart
            ) + characterIndex
            guard documentIndex < (textStorage?.length ?? 0) else { return nil }
            return documentIndex
        }
        return nil
    }

    /// TextKit 1: a line's used rect covers its glyphs and its line spacing,
    /// but not the blank space after its end or the paragraph spacing below.
    private func characterIndexUnderPointer(
        at location: CGPoint,
        layoutManager: NSLayoutManager,
        textContainer: NSTextContainer
    ) -> Int? {
        guard layoutManager.numberOfGlyphs > 0 else { return nil }
        let glyphIndex = layoutManager.glyphIndex(for: location, in: textContainer)
        let usedRect = layoutManager.lineFragmentUsedRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        guard usedRect.contains(location) else { return nil }
        let characterIndex = layoutManager.characterIndexForGlyph(at: glyphIndex)
        guard characterIndex < (textStorage?.length ?? 0) else { return nil }
        return characterIndex
    }

    // FIXME: This only works for "Copy" and "Search with Google".
    // Lookup, Translate, Share are using original strings
    override func attributedSubstring(
        forProposedRange range: NSRange,
        actualRange: NSRangePointer?
    ) -> NSAttributedString? {
        guard let original = super.attributedSubstring(
            forProposedRange: range,
            actualRange: actualRange
        ) else { return nil }

        return replaceAttachmentWithEquivalentText(
            in: original
        )
    }
    
}

#endif
