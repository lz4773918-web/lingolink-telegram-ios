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
