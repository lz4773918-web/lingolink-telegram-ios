import UIKit
import Display
import AccountContext
import SwiftSignalKit
import TelegramPresentationData

public final class LingoLinkResultController: ViewController {
    private let context: AccountContext
    private let original: String
    private let translated: String
    private let canCopy: Bool
    private let copyButton = UIButton(type: .system)

    public init(context: AccountContext, original: String, translated: String, canCopy: Bool) {
        self.context = context
        self.original = original; self.translated = translated; self.canCopy = canCopy
        super.init(navigationBarPresentationData: nil)
        self.title = "LingoLink 翻译"
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override public func loadDisplayNode() {
        self.displayNode = ViewControllerTracingNode()
        let theme = self.context.sharedContext.currentPresentationData.with { $0 }.theme.list
        self.displayNode.backgroundColor = theme.plainBackgroundColor

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        self.displayNode.view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: self.displayNode.view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: self.displayNode.view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: self.displayNode.view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: self.displayNode.view.bottomAnchor)
        ])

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

        let heading = UILabel()
        heading.text = "翻译结果"
        heading.font = .systemFont(ofSize: 24, weight: .bold)
        heading.textColor = theme.itemPrimaryTextColor
        content.addArrangedSubview(heading)

        content.addArrangedSubview(self.makeTextCard(title: "原文", text: self.original, theme: theme))
        content.addArrangedSubview(self.makeTextCard(title: "译文", text: self.translated, theme: theme))

        self.copyButton.setTitle("复制译文", for: .normal)
        self.copyButton.setTitleColor(.white, for: .normal)
        self.copyButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        self.copyButton.backgroundColor = theme.itemAccentColor
        self.copyButton.layer.cornerRadius = 11
        self.copyButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        self.copyButton.accessibilityLabel = "复制译文"
        self.copyButton.addTarget(self, action: #selector(self.copyTranslation), for: .touchUpInside)
        self.copyButton.isHidden = !self.canCopy
        content.addArrangedSubview(self.copyButton)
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
        titleLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        titleLabel.textColor = theme.itemSecondaryTextColor
        stack.addArrangedSubview(titleLabel)
        let bodyLabel = UILabel()
        bodyLabel.text = text
        bodyLabel.font = .preferredFont(forTextStyle: .body)
        bodyLabel.textColor = theme.itemPrimaryTextColor
        bodyLabel.numberOfLines = 0
        bodyLabel.isUserInteractionEnabled = true
        stack.addArrangedSubview(bodyLabel)
        return card
    }

    @objc private func copyTranslation() {
        UIPasteboard.general.string = self.translated
        self.copyButton.setTitle("已复制", for: .normal)
    }
}
