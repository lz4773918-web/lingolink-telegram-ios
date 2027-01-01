import UIKit
import Display
import SwiftSignalKit
import AsyncDisplayKit
import AccountContext
import PresentationDataUtils
import TelegramPresentationData

public final class LingoLinkResultController: ViewController {
    private let context: AccountContext
    private let original: String
    private let translated: String
    private let canCopy: Bool
    private let scrollView = UIScrollView()
    private let copyButton = UIButton(type: .system)

    public init(context: AccountContext, original: String, translated: String, canCopy: Bool) {
        self.context = context
        self.original = original
        self.translated = translated
        self.canCopy = canCopy
        let presentation = context.sharedContext.currentPresentationData.with { $0 }
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: presentation))
        self.title = "双语对照"
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override public func loadDisplayNode() {
        self.displayNode = ViewControllerTracingNode()
        let theme = self.context.sharedContext.currentPresentationData.with { $0 }.theme.list
        self.displayNode.backgroundColor = theme.blocksBackgroundColor
        self.scrollView.contentInsetAdjustmentBehavior = .never
        self.displayNode.view.addSubview(self.scrollView)

        let content = UIStackView()
        content.axis = .vertical
        content.spacing = 16
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 18),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -18),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 22),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -36)
        ])

        content.addArrangedSubview(self.makeTextCard(title: "原文", text: self.original, theme: theme))
        content.addArrangedSubview(self.makeTextCard(title: "译文", text: self.translated, theme: theme))

        self.displayNodeDidLoad()
        guard self.canCopy else { return }
        self.copyButton.setTitle("复制译文", for: .normal)
        self.copyButton.setTitleColor(theme.itemCheckColors.foregroundColor, for: .normal)
        self.copyButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        self.copyButton.titleLabel?.adjustsFontForContentSizeCategory = true
        self.copyButton.backgroundColor = theme.itemCheckColors.fillColor
        self.copyButton.layer.cornerRadius = 11
        self.copyButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        self.copyButton.addTarget(self, action: #selector(self.copyTranslation), for: .touchUpInside)
        content.addArrangedSubview(self.copyButton)
    }

    override public func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let top = self.navigationLayout(layout: layout).navigationFrame.maxY
        let width = min(640, max(0, layout.size.width - layout.safeInsets.left - layout.safeInsets.right))
        self.scrollView.frame = CGRect(x: (layout.size.width - width) / 2, y: top, width: width, height: max(0, layout.size.height - top - layout.insets(options: []).bottom))
    }

    private func makeTextCard(title: String, text: String, theme: PresentationThemeList) -> UIView {
        let card = UIView()
        card.backgroundColor = theme.itemBlocksBackgroundColor
        card.layer.cornerRadius = 14
        card.layer.masksToBounds = true
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 16),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16)
        ])
        let titleLabel = UILabel()
        titleLabel.text = title
        titleLabel.font = .preferredFont(forTextStyle: .footnote)
        titleLabel.adjustsFontForContentSizeCategory = true
        titleLabel.accessibilityTraits.insert(.header)
        titleLabel.textColor = theme.itemSecondaryTextColor
        stack.addArrangedSubview(titleLabel)
        let bodyLabel = UILabel()
        bodyLabel.text = text
        bodyLabel.font = .preferredFont(forTextStyle: .body)
        bodyLabel.textColor = theme.itemPrimaryTextColor
        bodyLabel.numberOfLines = 0
        bodyLabel.adjustsFontForContentSizeCategory = true
        stack.addArrangedSubview(bodyLabel)
        return card
    }

    @objc private func copyTranslation() {
        guard self.canCopy else { return }
        UIPasteboard.general.string = self.translated
        self.copyButton.setTitle("已复制", for: .normal)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.copyButton.setTitle("复制译文", for: .normal)
        }
    }
}
