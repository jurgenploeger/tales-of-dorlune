import SwiftUI
import UIKit

// The cartoon home's storybook (How to play's book button; Jurgen approved it for release, 2026-12-08):
// the art of storybook-review-07-edge-fill (art/cartoon/storybook, `tools/storybook_art.py`) laid out by
// book-motion-09-footer-clearance's numbers (its source/typeset.py), with storybook-controls-05's ribbons.
// Upright, one page at a time: the picture on top, its words on the paper under it. On its side, an open
// book: the picture on the left leaf, the words on the right. Pages curl over (`UIPageViewController`);
// with Reduce Motion they cross-fade in 150 ms.

/// The book's pictures, loaded once at 3 pixels a point.
enum StorybookArt {
    private static let folder = "art/cartoon/storybook"
    static let pageCount = 10
    static let available = Bundle.main.url(forResource: "single_page", withExtension: "png", subdirectory: folder) != nil

    private static var cache: [String: UIImage] = [:]

    static func image(_ name: String, _ ext: String = "png") -> UIImage? {
        if let hit = cache[name] { return hit }
        guard let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: folder),
              let data = try? Data(contentsOf: url), let image = UIImage(data: data, scale: 3) else { return nil }
        cache[name] = image
        return image
    }

    static func picture(_ page: Int) -> UIImage? { image(String(format: "page%02d", page), "jpg") }

    /// The open book's left or right half (its spine down the middle), for each leaf's own frame.
    static func leaf(right: Bool) -> UIImage? {
        let name = right ? "open_book_right" : "open_book_left"
        if let hit = cache[name] { return hit }
        guard let whole = image("open_book")?.cgImage else { return nil }
        let half = whole.width / 2
        let rect = CGRect(x: right ? whole.width - half : 0, y: 0, width: half, height: whole.height)
        guard let cut = whole.cropping(to: rect) else { return nil }
        let image = UIImage(cgImage: cut, scale: 3, orientation: .up)
        cache[name] = image
        return image
    }
}

/// One page's words and what its picture shows (for VoiceOver).
struct StorybookPage {
    let title: String
    let caption: String
    let alt: String

    /// The story's ten pages, their words those of the story pages (`IntroView`).
    static var all: [StorybookPage] {
        [
            StorybookPage(title: L("Tales of Dorlune"), caption: L("Once upon a time"),
                          alt: L("A red storybook with a golden tree on its cover, resting on a carved wooden stand.")),
            StorybookPage(title: L("Once upon a time"), caption: L("Long ago, the goddess Liora gathered the world's fairy tales into one land: Dorlune. Villages grew up between the stories, and adventurers came from far and wide to explore them."),
                          alt: L("An open book with a thatched village rising out of its pages, loose pages floating above.")),
            StorybookPage(title: L("Every tale found a home"), caption: L("Every tale found a home: Thumbelina's lotus pond, Snow White's forest, the Emerald Road to Oz and the golden sands of the Thousand and One Nights. For a long time, they all lived happily ever after."),
                          alt: L("A stone bridge over a lotus pond, with snowy mountains and a sandy road beyond.")),
            StorybookPage(title: L("The tales go wrong"), caption: L("Lately the tales have been going wrong. A Big Bad Wolf prowls the Snow White Forest. A Rat King has cut off the dwarves of Ingothold. A dragon drinks at the oasis in Genie Desert and scares away the caravans."),
                          alt: L("A wolf in a cap, a rat with a crown at a cave mouth, and a red dragon holding a cup.")),
            StorybookPage(title: L("Torn pages"), caption: L("Nobody knows why. Some say pages are being torn from Liora's great storybook, and every lost page lets a little more darkness in."),
                          alt: L("A page tearing loose from an open book, purple smoke trailing behind it.")),
            StorybookPage(title: L("A new adventurer"), caption: L("You arrive in Meadowbrook as a new adventurer, with the whole of Dorlune ahead of you."),
                          alt: L("A young adventurer with orange hair standing in a cobbled village square.")),
            StorybookPage(title: L("Three gifts"), caption: L("Elder Oak is waiting in the village square with three gifts. Find a companion, learn from the guild masters, and set the stories right, one tale at a time."),
                          alt: L("Elder Oak shows a sword, a ring and an egg on a little table.")),
            StorybookPage(title: L("Companions"), caption: L("Throw a Seal Stone at a monster to befriend it: the weaker it is, the likelier it works. Keep up to five."),
                          alt: L("The adventurer kneels beside a white bunny hatched from an egg.")),
            StorybookPage(title: L("Grow"), caption: L("Every five levels give a skill point. At level {level}, visit a guild master in town to become a Fighter, Mage or Beast Tamer.", ["level": Content.shared.classChoiceLevel]),
                          alt: L("The adventurer looks at a guild board showing a sword, a staff and a paw.")),
            StorybookPage(title: L("Quests"), caption: L("Roads join every place to its neighbours. Your journey starts in Meadowbrook. Quests open the roads further out, where stronger monsters live."),
                          alt: L("The adventurer holds up a map of the land, the bunny close by.")),
        ]
    }
}

/// Where everything goes, in points on the whole screen (book-motion-09's typeset.py).
struct StorybookLayout: Equatable {
    static let ink = Color(red: 0x49 / 255, green: 0x34 / 255, blue: 0x22 / 255)
    static let titleLine: CGFloat = 23
    static let bodyLine: CGFloat = 21
    /// The last page's Start your adventure button, and the room over it.
    static let startRow: CGFloat = 56

    let screen: CGSize
    let insets: EdgeInsets
    let wide: Bool

    var book: CGRect {
        let x = insets.leading + 24, y = insets.top + 24
        return CGRect(x: x, y: y, width: screen.width - insets.leading - insets.trailing - 48,
                      height: screen.height - insets.top - insets.bottom - 48)
    }

    var gutter: CGFloat { book.minX + book.width / 2 }
    var textWidth: CGFloat { wide ? book.width / 2 - 46 : book.width - 48 }
    var textX: CGFloat { wide ? gutter + 22 : book.minX + 24 }

    /// The footer's middle: under the page upright, under the right leaf on its side.
    var footerCentre: CGPoint {
        CGPoint(x: wide ? gutter + book.width / 4 : book.midX, y: book.maxY - 66)
    }

    var close: CGRect { CGRect(x: book.maxX - 58, y: book.minY + 6, width: 44, height: 44) }

    /// The picture's frame on its side: the left leaf inside its gold.
    var wideArt: CGRect {
        CGRect(x: book.minX + 22, y: book.minY + 23, width: gutter - 13 - book.minX - 22, height: book.height - 46)
    }

    /// One page's words and picture placed: the title's top, the picture, the caption's top, the font sizes.
    struct Placed {
        var titleY: CGFloat
        var art: CGRect
        var captionY: CGFloat
        var titleSize: CGFloat
        var bodySize: CGFloat
        var copyHeight: CGFloat
    }

    /// The same on every page (Jurgen, 2026-12-09: "things keep jumping between pages. Just have the image at
    /// the top and then the title and text underneath"): one font size for the whole book, the one the longest
    /// page fits at, and upright the picture pinned at the top at one size, the title under it, the words under
    /// that, all from the top down; the room for the last page's Start button kept on every page.
    func place(_ page: StorybookPage, last: Bool) -> Placed {
        let fit = bookFit
        let titleHeight = Self.lines(page.title, size: fit.titleSize, bold: true, width: textWidth) * Self.titleLine
        let copyHeight = (Self.lines(page.caption, size: fit.bodySize, bold: false, width: textWidth) - 1) * Self.bodyLine + 18
        if wide {
            let y = book.minY + 45
            return Placed(titleY: y, art: wideArt, captionY: y + titleHeight + 8,
                          titleSize: fit.titleSize, bodySize: fit.bodySize, copyHeight: copyHeight)
        }
        let art = CGRect(x: book.midX - fit.side / 2, y: book.minY + Self.artTop, width: fit.side, height: fit.side)
        let titleY = art.maxY + 14
        return Placed(titleY: titleY, art: art, captionY: titleY + titleHeight + 8,
                      titleSize: fit.titleSize, bodySize: fit.bodySize, copyHeight: copyHeight)
    }

    /// The picture's top, upright: under the close button's row.
    static let artTop: CGFloat = 56

    /// The whole book's font sizes and picture size: 17 and 19 points, a step smaller (to 14) where the longest
    /// page's words wouldn't fit under a picture 150 points or more; worked out once per screen and language.
    private struct Fit { var titleSize: CGFloat; var bodySize: CGFloat; var side: CGFloat }
    private static var fits: [String: Fit] = [:]

    private var bookFit: Fit {
        let key = "\(screen.width)x\(screen.height)-\(insets.top)-\(insets.bottom)-\(wide)-\(Localizer.shared.language)"
        if let fit = Self.fits[key] { return fit }
        let pages = StorybookPage.all
        var chosen = Fit(titleSize: 16, bodySize: 14, side: 120)
        for step in 0...3 {
            let bodySize = 17 - CGFloat(step), titleSize = 19 - CGFloat(step)
            let titleHeight = pages.map { Self.lines($0.title, size: titleSize, bold: true, width: textWidth) }.max()! * Self.titleLine
            let copyHeight = pages.map { (Self.lines($0.caption, size: bodySize, bold: false, width: textWidth) - 1) * Self.bodyLine + 18 }.max()!
            if wide {
                let room = book.maxY - 100 - (book.minY + 45)
                if titleHeight + 8 + copyHeight + Self.startRow <= room || step == 3 {
                    chosen = Fit(titleSize: titleSize, bodySize: bodySize, side: 0)
                    break
                }
            } else {
                let fixed = Self.artTop + 14 + titleHeight + 8 + copyHeight + Self.startRow + 100
                let side = min(textWidth, book.height - fixed)
                if side >= 150 || step == 3 {
                    chosen = Fit(titleSize: titleSize, bodySize: bodySize, side: max(side, 120))
                    break
                }
            }
        }
        Self.fits[key] = chosen
        return chosen
    }

    /// How many lines `text` wraps to at `width`.
    static func lines(_ text: String, size: CGFloat, bold: Bool, width: CGFloat) -> CGFloat {
        let font = UIFont(name: bold ? "AlloDorlune-Bold" : "AlloDorlune-Body", size: size) ?? .systemFont(ofSize: size)
        let height = (text as NSString).boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude),
                                                     options: [.usesLineFragmentOrigin], attributes: [.font: font], context: nil).height
        return max(1, (height / font.lineHeight).rounded())
    }

    /// The gap that brings a font's own lines to `line` points apart.
    static func spacing(size: CGFloat, bold: Bool, line: CGFloat) -> CGFloat {
        let font = UIFont(name: bold ? "AlloDorlune-Bold" : "AlloDorlune-Body", size: size) ?? .systemFont(ofSize: size)
        return max(0, line - font.lineHeight)
    }
}

/// What one leaf of the book shows: a whole page upright, or the picture or the words on their side.
enum StorybookLeafKind: Equatable {
    case single, art, words
}

/// A leaf drawn in its own frame (the book's frame upright, its half on its side), the words and picture
/// placed in the screen's points shifted to it.
struct StorybookLeaf: View {
    let page: Int
    let kind: StorybookLeafKind
    let layout: StorybookLayout
    var onStart: () -> Void = {}

    private var origin: CGPoint {
        kind == .words ? CGPoint(x: layout.gutter, y: layout.book.minY) : layout.book.origin
    }

    private var size: CGSize {
        kind == .single ? layout.book.size : CGSize(width: layout.book.width / 2, height: layout.book.height)
    }

    var body: some View {
        let pages = StorybookPage.all
        let story = pages[page]
        let last = page == pages.count - 1
        let placed = layout.place(story, last: last)
        ZStack(alignment: .topLeading) {
            paper
            if kind != .words {
                picture(placed.art)
            }
            if kind == .words {
                wideWords(story, placed: placed, last: last)
            } else if kind == .single {
                words(story, placed: placed, last: last)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    @ViewBuilder
    private var paper: some View {
        switch kind {
        case .single:
            if let image = StorybookArt.image("single_page") {
                Image(uiImage: image)
                    .resizable(capInsets: EdgeInsets(top: 17, leading: 17, bottom: 17, trailing: 17), resizingMode: .stretch)
            }
        case .art, .words:
            if let image = StorybookArt.leaf(right: kind == .words) {
                let outer: CGFloat = 17, inner: CGFloat = 8
                Image(uiImage: image)
                    .resizable(capInsets: EdgeInsets(top: 17, leading: kind == .art ? outer : inner,
                                                     bottom: 17, trailing: kind == .art ? inner : outer), resizingMode: .stretch)
            }
        }
    }

    private func picture(_ rect: CGRect) -> some View {
        Group {
            if let image = StorybookArt.picture(page) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: rect.width, height: rect.height)
                    .clipped()
                    // Its edges melt into the paper (review 07's edge fill).
                    .mask {
                        if let mask = StorybookArt.image("edge_mask") {
                            Image(uiImage: mask).resizable()
                        } else {
                            Rectangle()
                        }
                    }
            }
        }
        .offset(x: rect.minX - origin.x, y: rect.minY - origin.y)
    }

    private func words(_ story: StorybookPage, placed: StorybookLayout.Placed, last: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(story.title)
                .font(HUDStyle.font(placed.titleSize))
                .lineSpacing(StorybookLayout.spacing(size: placed.titleSize, bold: true, line: StorybookLayout.titleLine))
                .fixedSize(horizontal: false, vertical: true)
            Spacer().frame(height: max(0, placed.captionY - placed.titleY - titleHeight(story, placed)))
            Text(story.caption)
                .font(HUDStyle.body(placed.bodySize))
                .lineSpacing(StorybookLayout.spacing(size: placed.bodySize, bold: false, line: StorybookLayout.bodyLine))
                .fixedSize(horizontal: false, vertical: true)
            if last {
                Button(action: onStart) {
                    Text(L("Start your adventure")).lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, 12)
                }
                .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, gel: .gold))
                .fixedSize()
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
            }
        }
        .foregroundStyle(StorybookLayout.ink)
        .multilineTextAlignment(.leading)
        .frame(width: layout.textWidth, alignment: .leading)
        .offset(x: layout.textX - origin.x, y: placed.titleY - origin.y)
    }

    /// On its side, the right leaf's words from the gold top down, in the book's one size (`place`), a step
    /// smaller only if a page still won't fit above the footer (count and ribbons, 92 points off the bottom).
    private func wideWords(_ story: StorybookPage, placed: StorybookLayout.Placed, last: Bool) -> some View {
        let top = layout.book.minY + 45, bottom = layout.book.maxY - 92
        let size = placed.bodySize
        return ViewThatFits(in: .vertical) {
            wordBlock(story, body: size, last: last)
            wordBlock(story, body: size - 1, last: last)
            wordBlock(story, body: size - 2, last: last).minimumScaleFactor(0.8)
        }
        .frame(width: layout.textWidth, height: max(0, bottom - top), alignment: .top)
        .offset(x: layout.textX - origin.x, y: top - origin.y)
    }

    private func wordBlock(_ story: StorybookPage, body: CGFloat, last: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(story.title)
                .font(HUDStyle.font(body + 2))
                .fixedSize(horizontal: false, vertical: true)
            Text(story.caption)
                .font(HUDStyle.body(body))
                .lineSpacing(StorybookLayout.spacing(size: body, bold: false, line: StorybookLayout.bodyLine * body / 17))
                .fixedSize(horizontal: false, vertical: true)
            if last {
                startButton.padding(.top, 4)
            }
        }
        .foregroundStyle(StorybookLayout.ink)
        .multilineTextAlignment(.leading)
        .frame(width: layout.textWidth, alignment: .leading)
    }

    private var startButton: some View {
        Button(action: onStart) {
            Text(L("Start your adventure")).lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 12)
        }
        .buttonStyle(PixelButtonStyle(tint: HUDStyle.gold, gel: .gold))
        .fixedSize()
        .frame(maxWidth: .infinity)
    }

    private func titleHeight(_ story: StorybookPage, _ placed: StorybookLayout.Placed) -> CGFloat {
        let font = UIFont(name: "AlloDorlune-Bold", size: placed.titleSize) ?? .systemFont(ofSize: placed.titleSize)
        let lines = StorybookLayout.lines(story.title, size: placed.titleSize, bold: true, width: layout.textWidth)
        return lines * font.lineHeight + (lines - 1) * StorybookLayout.spacing(size: placed.titleSize, bold: true, line: StorybookLayout.titleLine)
    }
}

/// The whole book over the blurred clearing: the pages, the ribbons and count under them, the close button.
struct StorybookView: View {
    @Binding var page: Int
    let onClose: () -> Void
    /// Start your adventure, on the last page.
    let onStart: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let count = StorybookArt.pageCount

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let screen = CGSize(width: proxy.size.width + insets.leading + insets.trailing,
                                height: proxy.size.height + insets.top + insets.bottom)
            let layout = StorybookLayout(screen: screen, insets: insets, wide: screen.width > screen.height)
            ZStack(alignment: .topLeading) {
                backdrop
                pages(layout)
                    .frame(width: layout.book.width, height: layout.book.height)
                    .offset(x: layout.book.minX, y: layout.book.minY)
                reader(layout)
                footer(layout)
                closeButton(layout)
            }
            .frame(width: screen.width, height: screen.height, alignment: .topLeading)
            .offset(x: -insets.leading, y: -insets.top)
        }
    }

    private var backdrop: some View {
        ZStack {
            if HomeBackdrop.available {
                HomeBackdrop().blur(radius: 8)
            }
            Color.black.opacity(0.18)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func pages(_ layout: StorybookLayout) -> some View {
        if reduceMotion {
            // Reduce Motion: no curl, a 150 ms cross-fade; swipe or the ribbons to turn.
            ZStack {
                spread(page, layout)
                    .id(page)
                    .transition(.opacity)
            }
            .animation(.easeInOut(duration: 0.15), value: page)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 24).onEnded { drag in
                if drag.translation.width < -40 { turn(1) } else if drag.translation.width > 40 { turn(-1) }
            })
            .accessibilityHidden(true)
        } else {
            StorybookCurl(page: $page, layout: layout, count: count, onStart: onStart)
                .id(layout.wide)
        }
    }

    @ViewBuilder
    private func spread(_ index: Int, _ layout: StorybookLayout) -> some View {
        if layout.wide {
            HStack(spacing: 0) {
                StorybookLeaf(page: index, kind: .art, layout: layout).accessibilityHidden(true)
                StorybookLeaf(page: index, kind: .words, layout: layout, onStart: onStart)
            }
        } else {
            StorybookLeaf(page: index, kind: .single, layout: layout, onStart: onStart)
        }
    }

    /// VoiceOver reads the page as one: its caption, then what its picture shows; swipe up or down to turn.
    private func reader(_ layout: StorybookLayout) -> some View {
        let story = StorybookPage.all[min(page, count - 1)]
        return Color.clear
            .frame(width: layout.book.width, height: max(0, layout.book.height - 120))
            .offset(x: layout.book.minX, y: layout.book.minY + 50)
            .allowsHitTesting(false)
            .accessibilityElement()
            .accessibilityLabel(story.caption + " " + story.alt)
            .accessibilityValue(L("Page {n} of {total}", ["n": page + 1, "total": count]))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: turn(1)
                case .decrement: turn(-1)
                @unknown default: break
                }
            }
            .accessibilityAction(named: L("Next page")) { turn(1) }
            .accessibilityAction(named: L("Previous page")) { turn(-1) }
            .accessibilitySortPriority(2)
    }

    private func footer(_ layout: StorybookLayout) -> some View {
        let centre = layout.footerCentre
        return ZStack(alignment: .topLeading) {
            Text("\(page + 1) / \(count)")
                .font(HUDStyle.font(17))
                .monospacedDigit()
                .foregroundStyle(StorybookLayout.ink)
                .fixedSize()
                .frame(width: 80, height: 44)
                .offset(x: centre.x - 40, y: centre.y - 22)
                .accessibilityHidden(true)
            if page > 0 {
                ribbon("previous", label: L("Previous page")) { turn(-1) }
                    .offset(x: centre.x - 70 - 30, y: centre.y - 22)
            }
            if page < count - 1 {
                ribbon("next", label: L("Next page")) { turn(1) }
                    .offset(x: centre.x + 70 - 30, y: centre.y - 22)
            }
        }
    }

    private func ribbon(_ name: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if let image = StorybookArt.image(name) {
                Image(uiImage: image)
            }
        }
        .buttonStyle(StorybookPressStyle())
        .frame(width: 60, height: 44)
        .contentShape(Rectangle())
        .accessibilityLabel(label)
    }

    private func closeButton(_ layout: StorybookLayout) -> some View {
        Button(action: onClose) {
            if let image = StorybookArt.image("close") {
                Image(uiImage: image)
            }
        }
        .buttonStyle(StorybookPressStyle())
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .offset(x: layout.close.minX, y: layout.close.minY)
        .accessibilityLabel(L("Close the book"))
        .accessibilitySortPriority(1)
    }

    private func turn(_ step: Int) {
        let next = min(max(page + step, 0), count - 1)
        guard next != page else { return }
        SoundEffects.shared.play(.tap, volume: 0.6)
        if reduceMotion { withAnimation(.easeInOut(duration: 0.15)) { page = next } } else { page = next }
    }
}

/// The ribbons and close: darker and a touch smaller while held (no shrink with Reduce Motion).
private struct StorybookPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? -0.12 : 0)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

/// The pages curling over, as a book's do: one page upright (its spine on the left), an open book on its
/// side (the spine in the middle, each turned leaf the picture of the next spread on its back).
private struct StorybookCurl: UIViewControllerRepresentable {
    @Binding var page: Int
    let layout: StorybookLayout
    let count: Int
    let onStart: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIPageViewController {
        let controller = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal,
                                              options: [.spineLocation: NSNumber(value: (layout.wide ? UIPageViewController.SpineLocation.mid : .min).rawValue)])
        controller.isDoubleSided = layout.wide
        controller.dataSource = context.coordinator
        controller.delegate = context.coordinator
        controller.view.backgroundColor = .clear
        // Taps on the paper don't turn it (the ribbons do; the last page's button must stay a button).
        for recogniser in controller.gestureRecognizers where recogniser is UITapGestureRecognizer {
            recogniser.isEnabled = false
        }
        context.coordinator.shown = page
        controller.setViewControllers(context.coordinator.spread(page), direction: .forward, animated: false)
        return controller
    }

    func updateUIViewController(_ controller: UIPageViewController, context: Context) {
        let coordinator = context.coordinator
        coordinator.parent = self
        guard page != coordinator.shown, !coordinator.turning else { return }
        let forward = page > coordinator.shown
        coordinator.shown = page
        coordinator.turning = true
        controller.setViewControllers(coordinator.spread(page), direction: forward ? .forward : .reverse, animated: true) { _ in
            coordinator.turning = false
        }
    }

    final class Coordinator: NSObject, UIPageViewControllerDataSource, UIPageViewControllerDelegate {
        var parent: StorybookCurl
        var shown = 0
        var turning = false

        init(_ parent: StorybookCurl) { self.parent = parent }

        private var wide: Bool { parent.layout.wide }
        /// On its side the leaves run picture 0, words 0, picture 1, words 1…
        private var leaves: Int { wide ? parent.count * 2 : parent.count }

        func leaf(_ index: Int) -> UIViewController {
            let page = wide ? index / 2 : index
            let kind: StorybookLeafKind = wide ? (index % 2 == 0 ? .art : .words) : .single
            let view = StorybookLeaf(page: page, kind: kind, layout: parent.layout, onStart: parent.onStart)
                .accessibilityHidden(page != parent.count - 1)
            let host = LeafHost(rootView: AnyView(view))
            host.index = index
            host.view.backgroundColor = .clear
            return host
        }

        func spread(_ page: Int) -> [UIViewController] {
            wide ? [leaf(page * 2), leaf(page * 2 + 1)] : [leaf(page)]
        }

        func pageViewController(_ controller: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
            guard let index = (viewController as? LeafHost)?.index, index > 0 else { return nil }
            return leaf(index - 1)
        }

        func pageViewController(_ controller: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
            guard let index = (viewController as? LeafHost)?.index, index + 1 < leaves else { return nil }
            return leaf(index + 1)
        }

        func pageViewController(_ controller: UIPageViewController, didFinishAnimating finished: Bool,
                                previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
            guard completed, let index = (controller.viewControllers?.first as? LeafHost)?.index else { return }
            let page = wide ? index / 2 : index
            shown = page
            if parent.page != page {
                SoundEffects.shared.play(.tap, volume: 0.6)
                parent.page = page
            }
        }
    }

    final class LeafHost: UIHostingController<AnyView> {
        var index = 0
    }
}
