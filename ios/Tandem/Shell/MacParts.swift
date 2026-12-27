import SwiftUI

// Small Mac-only scaffolds shared by every page and panel. The look itself (glass cards,
// glow pills, hold to confirm, chips, rows) comes from Twofold/UI/Glass.swift.

/// A page in the main area: its caption and title go in the window's toolbar (`.macToolbar`);
/// its trailing controls sit at the top right of the content (they can be too many for the
/// toolbar in the smallest window), and the content scrolls under the toolbar on the page glow.
/// (The new planning screens use `MacScreen`, which fills the window's height.)
struct MacPageFrame<Trailing: View, Content: View>: View {
    var title: String
    var cap: String? = nil
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if Trailing.self != EmptyView.self {
                    HStack(spacing: 12) {
                        Spacer(minLength: 0)
                        trailing
                    }
                }
                content
            }
            .padding(.leading, MacScreenMetrics.leading).padding(.trailing, MacScreenMetrics.trailing)
            .padding(.top, 8).padding(.bottom, 40)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.automatic)
        .foregroundStyle(Tok.text)
        .macToolbar(cap: cap, title: title)
    }
}

extension MacPageFrame where Trailing == EmptyView {
    init(title: String, cap: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, cap: cap, trailing: { EmptyView() }, content: content)
    }
}

/// The side panel's frame: title, close (Esc), scrolling content, optional footer actions.
@MainActor
struct PanelFrame<Content: View, Footer: View>: View {
    var title: String
    var cap: String? = nil
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer
    @Environment(MacRouter.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                PageTitle(cap: cap, title: title).frame(maxWidth: .infinity, alignment: .leading)
                RoundButton(icon: "xmark", label: "Close", size: 36) { router.close() }
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) { content }
                    .padding(.horizontal, 24).padding(.bottom, 20)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            footer
                .padding(.horizontal, 24).padding(.vertical, 16)
        }
        .frame(width: 420)
        .frame(maxHeight: .infinity)
        .background {
            LinearGradient(colors: [Tok.sheetTop, Tok.sheetBottom], startPoint: .top, endPoint: .bottom)
        }
        .overlay(alignment: .leading) { Rectangle().fill(Tok.stroke).frame(width: 1) }
        .foregroundStyle(Tok.text)
    }
}

extension PanelFrame where Footer == EmptyView {
    init(title: String, cap: String? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, cap: cap, content: content, footer: { EmptyView() })
    }
}

/// A form field's label (small, soft) above its control.
struct FieldLabel: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.geist(12, .medium)).foregroundStyle(Tok.sub)
    }
}
