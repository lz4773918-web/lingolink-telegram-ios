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
        subtitle.text = "翻译设置只对这个聊天生效。关闭后，消息按原文收发。"
        subtitle.font = .systemFont(ofSize: 15)
        subtitle.textColor = theme.itemSecondaryTextColor
        subtitle.numberOfLines = 0
        content.addArrangedSubview(subtitle)

        let card = UIView()
        card.backgroundColor = theme.itemBlocksBackgroundColor
        card.layer.cornerRadius = 16
        card.layer.cornerCurve = .continuous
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
        let toggleDetail = UILabel()
        toggleDetail.text = "自动翻译收到的消息，并翻译你发出的文字"
        toggleDetail.font = .systemFont(ofSize: 13)
        toggleDetail.textColor = theme.itemSecondaryTextColor
        toggleDetail.numberOfLines = 0
        toggleCopy.addArrangedSubview(toggleTitle)
        toggleCopy.addArrangedSubview(toggleDetail)
        toggleRow.addArrangedSubview(toggleCopy)
        self.autoSwitch.onTintColor = theme.itemAccentColor
        self.autoSwitch.isOn = LingoLinkTranslationService.shared.isAutoTranslationEnabled(peerKey: self.peerKey)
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
        self.sendingLanguageButton.contentHorizontalAlignment = .right
        self.sendingLanguageButton.addTarget(self, action: #selector(self.chooseSendingLanguage), for: .touchUpInside)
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
        let receiveValue = UILabel()
        receiveValue.text = LingoLinkTranslationService.shared.readingTargetLanguage.uppercased()
        receiveValue.font = .systemFont(ofSize: 16, weight: .semibold)
        receiveValue.textColor = theme.itemSecondaryTextColor
        receiveRow.addArrangedSubview(receiveValue)
        cardStack.addArrangedSubview(receiveRow)

        self.accountStatusLabel.font = .systemFont(ofSize: 13)
        self.accountStatusLabel.textColor = theme.itemSecondaryTextColor
        self.accountStatusLabel.numberOfLines = 0
        content.addArrangedSubview(self.accountStatusLabel)
        if !LingoLinkTranslationService.shared.isSignedIn {
            let signInButton = UIButton(type: .system)
            signInButton.setTitle("登录 LingoLink 以使用翻译", for: .normal)
            signInButton.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
            signInButton.addTarget(self, action: #selector(self.openSignIn), for: .touchUpInside)
            content.addArrangedSubview(signInButton)
        }
        self.updateAccountStatus()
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
        self.sendingLanguageButton.setTitle(LingoLinkTranslationService.shared.sendingTargetLanguage(peerKey: self.peerKey).uppercased() + "  ›", for: .normal)
    }

    private func updateAccountStatus() {
        self.accountStatusLabel.text = LingoLinkTranslationService.shared.isSignedIn
            ? "翻译只在此聊天开启时运行；其他聊天保持原样。"
            : "当前未登录。开启后会保存此聊天的选择，登录 LingoLink 后即可翻译。"
    }

    @objc private func openSignIn() {
        presentLingoLinkSignIn(context: self.context, present: { [weak self] controller in self?.push(controller) })
    }
}

private final class LingoLinkSignInController: ViewController {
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
        self.displayNode.backgroundColor = presentationData.theme.chatList.backgroundColor
        let stack = UIStackView(arrangedSubviews: [emailField, passwordField, signInButton, registerButton, readingLanguageButton, languageButton, logoutButton, statusLabel])
        stack.axis = .vertical; stack.spacing = 14; stack.translatesAutoresizingMaskIntoConstraints = false
        self.displayNode.view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: self.displayNode.view.safeAreaLayoutGuide.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: self.displayNode.view.safeAreaLayoutGuide.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: self.displayNode.view.centerYAnchor),
            emailField.heightAnchor.constraint(equalToConstant: 46), passwordField.heightAnchor.constraint(equalToConstant: 46),
            signInButton.heightAnchor.constraint(equalToConstant: 46), logoutButton.heightAnchor.constraint(equalToConstant: 42)
        ])
        emailField.placeholder = "LingoLink 邮箱"; emailField.borderStyle = .roundedRect
        emailField.keyboardType = .emailAddress; emailField.autocapitalizationType = .none; emailField.autocorrectionType = .no
        emailField.textContentType = .username
        passwordField.placeholder = "密码"; passwordField.borderStyle = .roundedRect; passwordField.isSecureTextEntry = true; passwordField.textContentType = .password
        signInButton.setTitle("登录 LingoLink", for: .normal); signInButton.addTarget(self, action: #selector(signIn), for: .touchUpInside)
        registerButton.setTitle("注册 LingoLink 账号", for: .normal); registerButton.addTarget(self, action: #selector(registerAccount), for: .touchUpInside)
        readingLanguageButton.setTitle("收到消息翻译成：\(LingoLinkTranslationService.shared.readingTargetLanguage.uppercased())", for: .normal); readingLanguageButton.addTarget(self, action: #selector(changeReadingLanguage), for: .touchUpInside)
        languageButton.setTitle("发送消息翻译成：\(LingoLinkTranslationService.shared.sendingTargetLanguage.uppercased())", for: .normal); languageButton.addTarget(self, action: #selector(changeSendingLanguage), for: .touchUpInside)
        logoutButton.setTitle("退出 LingoLink", for: .normal); logoutButton.addTarget(self, action: #selector(logout), for: .touchUpInside)
        statusLabel.numberOfLines = 0; statusLabel.textAlignment = .center; statusLabel.textColor = presentationData.theme.list.itemSecondaryTextColor
        statusLabel.text = LingoLinkTranslationService.shared.isSignedIn ? "已登录。聊天自动翻译将使用 LingoLink。" : "登录后即可使用 LingoLink 翻译。"
    }

    @objc private func signIn() {
        guard let email = emailField.text?.trimmingCharacters(in: .whitespacesAndNewlines), !email.isEmpty,
              let password = passwordField.text, !password.isEmpty else {
            statusLabel.text = "请输入邮箱和密码。"; return
        }
        signInButton.isEnabled = false; statusLabel.text = "正在登录…"
        LingoLinkTranslationService.shared.login(email: email, password: password) { [weak self] result in
            guard let self else { return }; self.signInButton.isEnabled = true
            switch result {
            case .success: self.statusLabel.text = "登录成功。现在可以使用 LingoLink 翻译。"
            case let .failure(error): self.statusLabel.text = error.localizedDescription
            }
        }
    }

    @objc private func logout() {
        LingoLinkTranslationService.shared.logout(); statusLabel.text = "已退出 LingoLink。"
    }

    @objc private func registerAccount() {
        guard let email = emailField.text?.trimmingCharacters(in: .whitespacesAndNewlines), !email.isEmpty,
              let password = passwordField.text, password.count >= 10 else {
            statusLabel.text = "请输入邮箱和至少 10 位密码。"; return
        }
        registerButton.isEnabled = false; statusLabel.text = "正在创建 LingoLink 账号…"
        LingoLinkTranslationService.shared.register(email: email, password: password) { [weak self] result in
            guard let self else { return }; self.registerButton.isEnabled = true
            switch result {
            case .success: self.statusLabel.text = LingoLinkTranslationService.shared.isSignedIn ? "注册并登录成功。" : "注册已提交；如需验证邮箱或授权此设备，请先完成对应步骤，再登录。"
            case let .failure(error): self.statusLabel.text = error.localizedDescription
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
        let alert = UIAlertController(title: title, message: nil, preferredStyle: .actionSheet)
        for (name, code) in languages {
            alert.addAction(UIAlertAction(title: name, style: .default, handler: { [weak self] _ in
                if reading {
                    LingoLinkTranslationService.shared.setReadingLanguage(code)
                    self?.readingLanguageButton.setTitle("收到消息翻译成：\(code.uppercased())", for: .normal)
                } else {
                    LingoLinkTranslationService.shared.setSendingLanguage(code)
                    self?.languageButton.setTitle("发送消息翻译成：\(code.uppercased())", for: .normal)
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
