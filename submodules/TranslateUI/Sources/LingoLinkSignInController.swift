import UIKit
import Display
import AccountContext
import SwiftSignalKit
import TelegramPresentationData
import PresentationDataUtils
import TelegramCore

public func presentLingoLinkSignIn(context: AccountContext, present: @escaping (ViewController) -> Void) {
    present(LingoLinkSignInController(context: context))
}

public func presentLingoLinkChatSettings(context: AccountContext, peerKey: String, peerTitle: String, present: @escaping (ViewController) -> Void) {
    present(LingoLinkChatSettingsController(context: context, peerKey: peerKey, peerTitle: peerTitle))
}

private final class LingoLinkChatSettingsController: ViewController {
    private let context: AccountContext
    private let peerKey: String
    private let peerTitle: String
    private let autoSwitch = UISwitch()
    private let sendingLanguageButton = UIButton(type: .system)
    private let accountStatusLabel = UILabel()
    private let toggleDetailLabel = UILabel()
    private let receiveValueLabel = UILabel()
    private var signedInDisposable: Disposable?
    private var readingLanguageDisposable: Disposable?
    private var signInButton: UIButton?

    init(context: AccountContext, peerKey: String, peerTitle: String) {
        self.context = context
        self.peerKey = peerKey
        self.peerTitle = peerTitle
        super.init(navigationBarPresentationData: nil)
        self.title = "聊天翻译"
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadDisplayNode() {
        self.displayNode = ViewControllerTracingNode()
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        let theme = presentationData.theme.list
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
        content.spacing = 18
        content.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 18),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -18),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 24),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -36)
        ])

        let heading = UILabel()
        heading.text = self.peerTitle.isEmpty ? "当前聊天" : self.peerTitle
        heading.font = .systemFont(ofSize: 25, weight: .bold)
        heading.textColor = theme.itemPrimaryTextColor
        heading.numberOfLines = 2
        content.addArrangedSubview(heading)

        let subtitle = UILabel()
        subtitle.text = "是否自动翻译和发送目标语言只对这个聊天生效；收到消息的目标语言为全局设置。"
        subtitle.font = .systemFont(ofSize: 15)
        subtitle.textColor = theme.itemSecondaryTextColor
        subtitle.numberOfLines = 0
        content.addArrangedSubview(subtitle)

        let card = UIView()
        card.backgroundColor = theme.itemBlocksBackgroundColor
        card.layer.cornerRadius = 16
        card.translatesAutoresizingMaskIntoConstraints = false
        let cardStack = UIStackView()
        cardStack.axis = .vertical
        cardStack.spacing = 0
        cardStack.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(cardStack)
        NSLayoutConstraint.activate([
            cardStack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            cardStack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -16),
            cardStack.topAnchor.constraint(equalTo: card.topAnchor, constant: 14),
            cardStack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -14)
        ])
        content.addArrangedSubview(card)

        let toggleRow = UIStackView()
        toggleRow.axis = .horizontal
        toggleRow.alignment = .center
        toggleRow.spacing = 12
        let toggleCopy = UIStackView()
        toggleCopy.axis = .vertical
        toggleCopy.spacing = 4
        let toggleTitle = UILabel()
        toggleTitle.text = "双向自动翻译"
        toggleTitle.font = .systemFont(ofSize: 17, weight: .semibold)
        toggleTitle.textColor = theme.itemPrimaryTextColor
        self.toggleDetailLabel.text = "自动翻译收到的消息，并翻译你发出的文字"
        self.toggleDetailLabel.font = .systemFont(ofSize: 13)
        self.toggleDetailLabel.textColor = theme.itemSecondaryTextColor
        self.toggleDetailLabel.numberOfLines = 0
        toggleCopy.addArrangedSubview(toggleTitle)
        toggleCopy.addArrangedSubview(self.toggleDetailLabel)
        toggleRow.addArrangedSubview(toggleCopy)
        self.autoSwitch.onTintColor = theme.itemAccentColor
        self.autoSwitch.isOn = LingoLinkTranslationService.shared.isAutoTranslationEnabled(peerKey: self.peerKey)
        self.autoSwitch.accessibilityLabel = "当前聊天双向自动翻译"
        self.autoSwitch.accessibilityHint = "只影响这个聊天中的收发消息"
        self.autoSwitch.addTarget(self, action: #selector(self.toggleAutomaticTranslation), for: .valueChanged)
        toggleRow.addArrangedSubview(self.autoSwitch)
        cardStack.addArrangedSubview(toggleRow)

        let separator = UIView()
        separator.backgroundColor = theme.itemBlocksSeparatorColor
        separator.translatesAutoresizingMaskIntoConstraints = false
        separator.heightAnchor.constraint(equalToConstant: UIScreenPixel).isActive = true
        let separatorInset = UIView()
        separatorInset.addSubview(separator)
        NSLayoutConstraint.activate([
            separator.leadingAnchor.constraint(equalTo: separatorInset.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: separatorInset.trailingAnchor),
            separator.topAnchor.constraint(equalTo: separatorInset.topAnchor, constant: 14),
            separator.bottomAnchor.constraint(equalTo: separatorInset.bottomAnchor)
        ])
        cardStack.addArrangedSubview(separatorInset)

        let languageRow = UIStackView()
        languageRow.axis = .horizontal
        languageRow.alignment = .center
        languageRow.spacing = 8
        languageRow.translatesAutoresizingMaskIntoConstraints = false
        let languageCopy = UIStackView()
        languageCopy.axis = .vertical
        languageCopy.spacing = 4
        let languageTitle = UILabel()
        languageTitle.text = "发送翻译语言"
        languageTitle.font = .systemFont(ofSize: 17, weight: .semibold)
        languageTitle.textColor = theme.itemPrimaryTextColor
        let languageDetail = UILabel()
        languageDetail.text = "按联系人选择，对其他聊天没有影响"
        languageDetail.font = .systemFont(ofSize: 13)
        languageDetail.textColor = theme.itemSecondaryTextColor
        languageDetail.numberOfLines = 0
        languageCopy.addArrangedSubview(languageTitle)
        languageCopy.addArrangedSubview(languageDetail)
        languageRow.addArrangedSubview(languageCopy)
        self.sendingLanguageButton.setTitle(nil, for: .normal)
        self.sendingLanguageButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        self.sendingLanguageButton.setTitleColor(theme.itemAccentColor, for: .normal)
        self.sendingLanguageButton.backgroundColor = theme.itemAccentColor.withAlphaComponent(0.10)
        self.sendingLanguageButton.layer.cornerRadius = 9
        self.sendingLanguageButton.contentEdgeInsets = UIEdgeInsets(top: 7, left: 10, bottom: 7, right: 10)
        self.sendingLanguageButton.contentHorizontalAlignment = .right
        self.sendingLanguageButton.addTarget(self, action: #selector(self.chooseSendingLanguage), for: .touchUpInside)
        self.sendingLanguageButton.accessibilityLabel = "设置当前聊天发送翻译语言"
        self.sendingLanguageButton.accessibilityHint = "选择只应用于当前聊天的发送目标语言"
        languageRow.addArrangedSubview(self.sendingLanguageButton)
        cardStack.addArrangedSubview(languageRow)
        self.updateSendingLanguageTitle()

        let receiveSeparator = UIView()
        receiveSeparator.backgroundColor = theme.itemBlocksSeparatorColor
        receiveSeparator.translatesAutoresizingMaskIntoConstraints = false
        receiveSeparator.heightAnchor.constraint(equalToConstant: UIScreenPixel).isActive = true
        let receiveSeparatorInset = UIView()
        receiveSeparatorInset.addSubview(receiveSeparator)
        NSLayoutConstraint.activate([
            receiveSeparator.leadingAnchor.constraint(equalTo: receiveSeparatorInset.leadingAnchor),
            receiveSeparator.trailingAnchor.constraint(equalTo: receiveSeparatorInset.trailingAnchor),
            receiveSeparator.topAnchor.constraint(equalTo: receiveSeparatorInset.topAnchor, constant: 14),
            receiveSeparator.bottomAnchor.constraint(equalTo: receiveSeparatorInset.bottomAnchor)
        ])
        cardStack.addArrangedSubview(receiveSeparatorInset)

        let receiveRow = UIStackView()
        receiveRow.axis = .horizontal
        receiveRow.alignment = .center
        receiveRow.spacing = 10
        receiveRow.translatesAutoresizingMaskIntoConstraints = false
        let receiveCopy = UIStackView()
        receiveCopy.axis = .vertical
        receiveCopy.spacing = 4
        let receiveTitle = UILabel()
        receiveTitle.text = "收到消息显示为"
        receiveTitle.font = .systemFont(ofSize: 17, weight: .semibold)
        receiveTitle.textColor = theme.itemPrimaryTextColor
        let receiveDetail = UILabel()
        receiveDetail.text = "可在账号与翻译设置中更改"
        receiveDetail.font = .systemFont(ofSize: 13)
        receiveDetail.textColor = theme.itemSecondaryTextColor
        receiveCopy.addArrangedSubview(receiveTitle)
        receiveCopy.addArrangedSubview(receiveDetail)
        receiveRow.addArrangedSubview(receiveCopy)
        self.receiveValueLabel.text = LingoLinkTranslationService.shared.readingTargetLanguage.uppercased()
        self.receiveValueLabel.font = .systemFont(ofSize: 16, weight: .semibold)
        self.receiveValueLabel.textColor = theme.itemSecondaryTextColor
        self.receiveValueLabel.accessibilityLabel = "收到消息翻译语言"
        self.receiveValueLabel.accessibilityValue = self.receiveValueLabel.text
        receiveRow.addArrangedSubview(self.receiveValueLabel)
        cardStack.addArrangedSubview(receiveRow)

        self.accountStatusLabel.font = .systemFont(ofSize: 13)
        self.accountStatusLabel.textColor = theme.itemSecondaryTextColor
        self.accountStatusLabel.numberOfLines = 0
        content.addArrangedSubview(self.accountStatusLabel)
        let signInButton = UIButton(type: .system)
        signInButton.setTitle("登录 LingoLink 以使用翻译", for: .normal)
        signInButton.setTitleColor(.white, for: .normal)
        signInButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        signInButton.backgroundColor = theme.itemAccentColor
        signInButton.layer.cornerRadius = 11
        signInButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        signInButton.addTarget(self, action: #selector(self.openSignIn), for: .touchUpInside)
        signInButton.accessibilityLabel = "登录 LingoLink 以使用翻译"
        self.signInButton = signInButton
        content.addArrangedSubview(signInButton)
        self.updateAccountStatus()
        self.signedInDisposable = (LingoLinkTranslationService.shared.signedInSignal |> deliverOnMainQueue).startStrict(next: { [weak self] _ in
            self?.updateAccountStatus()
        })
        self.readingLanguageDisposable = (LingoLinkTranslationService.shared.readingLanguageSignal |> deliverOnMainQueue).startStrict(next: { [weak self] language in
            guard let self else { return }
            self.receiveValueLabel.text = language.uppercased()
            self.receiveValueLabel.accessibilityValue = language.uppercased()
            self.updateAccountStatus()
        })
    }

    deinit {
        self.signedInDisposable?.dispose()
        self.readingLanguageDisposable?.dispose()
    }

    @objc private func toggleAutomaticTranslation() {
        LingoLinkTranslationService.shared.setAutoTranslationEnabled(self.autoSwitch.isOn, peerKey: self.peerKey)
        self.updateAccountStatus()
    }

    @objc private func chooseSendingLanguage() {
        let languages = [("English", "en"), ("简体中文", "zh"), ("日本語", "ja"), ("한국어", "ko"), ("Français", "fr"), ("Deutsch", "de"), ("Español", "es"), ("Русский", "ru")]
        let current = LingoLinkTranslationService.shared.sendingTargetLanguage(peerKey: self.peerKey).uppercased()
        let picker = UIAlertController(title: "发送翻译语言", message: "只影响这个聊天", preferredStyle: .actionSheet)
        for (name, code) in languages {
            picker.addAction(UIAlertAction(title: code.uppercased() == current ? "✓ \(name)" : name, style: .default, handler: { [weak self] _ in
                guard let self else { return }
                LingoLinkTranslationService.shared.setSendingTargetLanguage(code, peerKey: self.peerKey)
                self.updateSendingLanguageTitle()
                self.updateAccountStatus()
            }))
        }
        picker.addAction(UIAlertAction(title: self.context.sharedContext.currentPresentationData.with { $0 }.strings.Common_Cancel, style: .cancel))
        if let popover = picker.popoverPresentationController {
            popover.sourceView = self.sendingLanguageButton
            popover.sourceRect = self.sendingLanguageButton.bounds
        }
        self.present(picker, animated: true)
    }

    private func updateSendingLanguageTitle() {
        let language = LingoLinkTranslationService.shared.sendingTargetLanguage(peerKey: self.peerKey).uppercased()
        self.sendingLanguageButton.setTitle(language + "  ›", for: .normal)
        self.sendingLanguageButton.accessibilityValue = language
    }

    private func updateAccountStatus() {
        self.signInButton?.isHidden = LingoLinkTranslationService.shared.isSignedIn
        if LingoLinkTranslationService.shared.isSignedIn {
            if self.autoSwitch.isOn {
                self.toggleDetailLabel.text = "已开启 · 收到翻译为 \(LingoLinkTranslationService.shared.readingTargetLanguage.uppercased())，发出翻译为 \(LingoLinkTranslationService.shared.sendingTargetLanguage(peerKey: self.peerKey).uppercased())"
                self.accountStatusLabel.text = "仅影响这个聊天。关闭后，其他聊天和消息不会受影响。"
            } else {
                self.toggleDetailLabel.text = "已关闭 · 此聊天的消息保持原文"
                self.accountStatusLabel.text = "开启后才会自动翻译这个聊天。其他联系人可单独设置。"
            }
        } else {
            self.toggleDetailLabel.text = self.autoSwitch.isOn ? "已保存选择 · 登录后开始翻译" : "登录后可只翻译选中的聊天"
            self.accountStatusLabel.text = "当前未登录 LingoLink。你的联系人选择会保留，登录后即可使用。"
        }
    }

    @objc private func openSignIn() {
        presentLingoLinkSignIn(context: self.context, present: { [weak self] controller in self?.push(controller) })
    }
}

private final class LingoLinkSignInController: ViewController, UITextFieldDelegate {
    private let context: AccountContext
    private let emailField = UITextField()
    private let passwordField = UITextField()
    private let statusLabel = UILabel()
    private let signInButton = UIButton(type: .system)
    private let logoutButton = UIButton(type: .system)
    private let registerButton = UIButton(type: .system)
    private let languageButton = UIButton(type: .system)
    private let readingLanguageButton = UIButton(type: .system)

    init(context: AccountContext) {
        self.context = context
        super.init(navigationBarPresentationData: nil)
        self.title = "LingoLink 翻译"
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func loadDisplayNode() {
        self.displayNode = ViewControllerTracingNode()
        let presentationData = self.context.sharedContext.currentPresentationData.with { $0 }
        let theme = presentationData.theme.list
        self.displayNode.backgroundColor = theme.plainBackgroundColor

        let scrollView = UIScrollView()
        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.keyboardDismissMode = .interactive
        self.displayNode.view.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.leadingAnchor.constraint(equalTo: self.displayNode.view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: self.displayNode.view.trailingAnchor),
            scrollView.topAnchor.constraint(equalTo: self.displayNode.view.safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: self.displayNode.view.bottomAnchor)
        ])

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 18
        stack.translatesAutoresizingMaskIntoConstraints = false
        scrollView.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor, constant: 18),
            stack.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor, constant: -18),
            stack.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor, constant: 24),
            stack.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor, constant: -24),
            stack.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor, constant: -36)
        ])

        let heading = UILabel()
        heading.text = "LingoLink 翻译"
        heading.font = .systemFont(ofSize: 25, weight: .bold)
        heading.textColor = theme.itemPrimaryTextColor
        stack.addArrangedSubview(heading)
        let subtitle = UILabel()
        subtitle.text = "登录账号，设置双向翻译语言。每个聊天可单独决定是否自动翻译。"
        subtitle.font = .systemFont(ofSize: 15)
        subtitle.textColor = theme.itemSecondaryTextColor
        subtitle.numberOfLines = 0
        stack.addArrangedSubview(subtitle)

        let accountCard = self.makeCard(backgroundColor: theme.itemBlocksBackgroundColor)
        let accountStack = UIStackView()
        accountStack.axis = .vertical
        accountStack.spacing = 12
        accountStack.translatesAutoresizingMaskIntoConstraints = false
        accountCard.addSubview(accountStack)
        NSLayoutConstraint.activate([
            accountStack.leadingAnchor.constraint(equalTo: accountCard.leadingAnchor, constant: 16),
            accountStack.trailingAnchor.constraint(equalTo: accountCard.trailingAnchor, constant: -16),
            accountStack.topAnchor.constraint(equalTo: accountCard.topAnchor, constant: 16),
            accountStack.bottomAnchor.constraint(equalTo: accountCard.bottomAnchor, constant: -16)
        ])
        stack.addArrangedSubview(accountCard)

        self.configureTextField(self.emailField, placeholder: "LingoLink 邮箱", theme: theme)
        self.emailField.keyboardType = .emailAddress
        self.emailField.autocapitalizationType = .none
        self.emailField.autocorrectionType = .no
        self.emailField.delegate = self
        emailField.textContentType = .username
        accountStack.addArrangedSubview(self.emailField)
        self.configureTextField(self.passwordField, placeholder: "密码", theme: theme)
        self.passwordField.isSecureTextEntry = true
        self.passwordField.textContentType = .password
        self.passwordField.returnKeyType = .done
        self.passwordField.delegate = self
        accountStack.addArrangedSubview(self.passwordField)
        self.emailField.heightAnchor.constraint(equalToConstant: 48).isActive = true
        self.passwordField.heightAnchor.constraint(equalToConstant: 48).isActive = true

        self.signInButton.setTitle("登录 LingoLink", for: .normal)
        self.signInButton.setTitleColor(.white, for: .normal)
        self.signInButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
        self.signInButton.backgroundColor = theme.itemAccentColor
        self.signInButton.layer.cornerRadius = 11
        self.signInButton.heightAnchor.constraint(equalToConstant: 48).isActive = true
        self.signInButton.addTarget(self, action: #selector(signIn), for: .touchUpInside)
        accountStack.addArrangedSubview(self.signInButton)

        self.registerButton.setTitle("注册 LingoLink 账号", for: .normal)
        self.registerButton.setTitleColor(theme.itemAccentColor, for: .normal)
        self.registerButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .semibold)
        self.registerButton.heightAnchor.constraint(equalToConstant: 42).isActive = true
        self.registerButton.addTarget(self, action: #selector(registerAccount), for: .touchUpInside)
        accountStack.addArrangedSubview(self.registerButton)

        let languageCard = self.makeCard(backgroundColor: theme.itemBlocksBackgroundColor)
        let languageStack = UIStackView()
        languageStack.axis = .vertical
        languageStack.spacing = 10
        languageStack.translatesAutoresizingMaskIntoConstraints = false
        languageCard.addSubview(languageStack)
        NSLayoutConstraint.activate([
            languageStack.leadingAnchor.constraint(equalTo: languageCard.leadingAnchor, constant: 16),
            languageStack.trailingAnchor.constraint(equalTo: languageCard.trailingAnchor, constant: -16),
            languageStack.topAnchor.constraint(equalTo: languageCard.topAnchor, constant: 14),
            languageStack.bottomAnchor.constraint(equalTo: languageCard.bottomAnchor, constant: -14)
        ])
        stack.addArrangedSubview(languageCard)

        self.configureLanguageButton(self.readingLanguageButton, title: "收到消息翻译成", value: LingoLinkTranslationService.shared.readingTargetLanguage, color: theme.itemAccentColor)
        self.readingLanguageButton.addTarget(self, action: #selector(self.changeReadingLanguage), for: .touchUpInside)
        languageStack.addArrangedSubview(self.readingLanguageButton)
        self.configureLanguageButton(self.languageButton, title: "默认发送语言", value: LingoLinkTranslationService.shared.sendingTargetLanguage, color: theme.itemAccentColor)
        self.languageButton.addTarget(self, action: #selector(self.changeSendingLanguage), for: .touchUpInside)
        languageStack.addArrangedSubview(self.languageButton)

        self.statusLabel.numberOfLines = 0
        self.statusLabel.textAlignment = .left
        self.statusLabel.font = .systemFont(ofSize: 13)
        self.statusLabel.textColor = theme.itemSecondaryTextColor
        stack.addArrangedSubview(self.statusLabel)

        self.logoutButton.setTitle("退出 LingoLink", for: .normal)
        self.logoutButton.setTitleColor(theme.itemSecondaryTextColor, for: .normal)
        self.logoutButton.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        self.logoutButton.heightAnchor.constraint(equalToConstant: 42).isActive = true
        self.logoutButton.addTarget(self, action: #selector(self.logout), for: .touchUpInside)
        stack.addArrangedSubview(self.logoutButton)
        self.updateAuthControls()
        self.updateStatus(LingoLinkTranslationService.shared.isSignedIn ? "已登录。自动翻译只会作用于单独开启的聊天。" : "登录后即可使用 LingoLink 翻译。", isError: false)
    }

    private func makeCard(backgroundColor: UIColor) -> UIView {
        let view = UIView()
        view.backgroundColor = backgroundColor
        view.layer.cornerRadius = 14
        view.layer.masksToBounds = true
        return view
    }

    private func configureTextField(_ field: UITextField, placeholder: String, theme: PresentationThemeList) {
        field.placeholder = placeholder
        field.borderStyle = .roundedRect
        field.backgroundColor = theme.plainBackgroundColor
        field.textColor = theme.itemPrimaryTextColor
        field.tintColor = theme.itemAccentColor
        field.clearButtonMode = .whileEditing
        field.returnKeyType = .next
    }

    private func configureLanguageButton(_ button: UIButton, title: String, value: String, color: UIColor) {
        button.contentHorizontalAlignment = .left
        button.titleLabel?.font = .systemFont(ofSize: 16, weight: .medium)
        button.setTitleColor(color, for: .normal)
        button.heightAnchor.constraint(equalToConstant: 42).isActive = true
        self.updateLanguageButtonTitle(button, title: title, value: value)
        button.accessibilityHint = "点按选择翻译语言"
    }

    private func updateLanguageButtonTitle(_ button: UIButton, title: String, value: String) {
        button.setTitle("\(title)  ·  \(value.uppercased())   ›", for: .normal)
        button.accessibilityLabel = "\(title)，当前 \(value.uppercased())"
    }

    private func updateStatus(_ text: String, isError: Bool) {
        let theme = self.context.sharedContext.currentPresentationData.with { $0 }.theme.list
        self.statusLabel.text = text
        self.statusLabel.textColor = isError ? theme.itemDestructiveColor : theme.itemSecondaryTextColor
    }

    private func updateAuthControls() {
        let isSignedIn = LingoLinkTranslationService.shared.isSignedIn
        self.emailField.isHidden = isSignedIn
        self.passwordField.isHidden = isSignedIn
        self.signInButton.isHidden = isSignedIn
        self.registerButton.isHidden = isSignedIn
        self.logoutButton.isHidden = !isSignedIn
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === self.emailField {
            self.passwordField.becomeFirstResponder()
        } else {
            self.passwordField.resignFirstResponder()
            self.signIn()
        }
        return true
    }

    @objc private func signIn() {
        guard let email = emailField.text?.trimmingCharacters(in: .whitespacesAndNewlines), !email.isEmpty,
              let password = passwordField.text, !password.isEmpty else {
            self.updateStatus("请输入邮箱和密码。", isError: true)
            return
        }
        signInButton.isEnabled = false
        registerButton.isEnabled = false
        signInButton.alpha = 0.62
        registerButton.alpha = 0.62
        self.updateStatus("正在登录…", isError: false)
        LingoLinkTranslationService.shared.login(email: email, password: password) { [weak self] result in
            guard let self else { return }
            self.signInButton.isEnabled = true
            self.registerButton.isEnabled = true
            self.signInButton.alpha = 1.0
            self.registerButton.alpha = 1.0
            switch result {
            case .success:
                self.updateAuthControls()
                self.updateStatus("登录成功。自动翻译只会作用于单独开启的聊天。", isError: false)
            case let .failure(error):
                self.updateStatus(error.localizedDescription, isError: true)
            }
        }
    }

    @objc private func logout() {
        LingoLinkTranslationService.shared.logout()
        self.updateAuthControls()
        self.updateStatus("已退出 LingoLink。", isError: false)
    }

    @objc private func registerAccount() {
        guard let email = emailField.text?.trimmingCharacters(in: .whitespacesAndNewlines), !email.isEmpty,
              let password = passwordField.text, password.count >= 10 else {
            self.updateStatus("请输入邮箱和至少 10 位密码。", isError: true)
            return
        }
        registerButton.isEnabled = false
        signInButton.isEnabled = false
        registerButton.alpha = 0.62
        signInButton.alpha = 0.62
        self.updateStatus("正在创建 LingoLink 账号…", isError: false)
        LingoLinkTranslationService.shared.register(email: email, password: password) { [weak self] result in
            guard let self else { return }
            self.registerButton.isEnabled = true
            self.signInButton.isEnabled = true
            self.registerButton.alpha = 1.0
            self.signInButton.alpha = 1.0
            switch result {
            case .success:
                let signedIn = LingoLinkTranslationService.shared.isSignedIn
                self.updateAuthControls()
                self.updateStatus(signedIn ? "注册并登录成功。" : "注册已提交；如需验证邮箱或授权此设备，请完成验证后再登录。", isError: false)
            case let .failure(error):
                self.updateStatus(error.localizedDescription, isError: true)
            }
        }
    }

    @objc private func changeReadingLanguage() {
        self.presentLanguagePicker(from: self.readingLanguageButton, title: "收到消息翻译成", reading: true)
    }

    @objc private func changeSendingLanguage() {
        self.presentLanguagePicker(from: self.languageButton, title: "发送消息翻译成", reading: false)
    }

    private func presentLanguagePicker(from sourceView: UIView, title: String, reading: Bool) {
        let languages = [("简体中文", "zh"), ("English", "en"), ("日本語", "ja"), ("한국어", "ko"), ("Français", "fr"), ("Deutsch", "de"), ("Español", "es"), ("Русский", "ru")]
        let currentLanguage = reading ? LingoLinkTranslationService.shared.readingTargetLanguage : LingoLinkTranslationService.shared.sendingTargetLanguage
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        for (name, code) in languages {
            let optionTitle = code == currentLanguage ? "✓  \(name)" : name
            alert.addAction(UIAlertAction(title: optionTitle, style: .default, handler: { [weak self] _ in
                guard let self else { return }
                let accentColor = self.context.sharedContext.currentPresentationData.with { $0 }.theme.list.itemAccentColor
                if reading {
                    LingoLinkTranslationService.shared.setReadingLanguage(code)
                    self.updateLanguageButtonTitle(self.readingLanguageButton, title: "收到消息翻译成", value: code)
                    self.readingLanguageButton.setTitleColor(accentColor, for: .normal)
                } else {
                    LingoLinkTranslationService.shared.setSendingLanguage(code)
                    self.updateLanguageButtonTitle(self.languageButton, title: "默认发送语言", value: code)
                    self.languageButton.setTitleColor(accentColor, for: .normal)
                }
            }))
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        if let popover = alert.popoverPresentationController {
            popover.sourceView = sourceView
            popover.sourceRect = sourceView.bounds
            popover.permittedArrowDirections = .any
        }
        self.present(alert, animated: true)
    }
}
