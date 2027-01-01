import UIKit
import Display
import AsyncDisplayKit
import AccountContext
import SwiftSignalKit
import TelegramPresentationData
import PresentationDataUtils

public func presentLingoLinkSignIn(context: AccountContext, present: @escaping (ViewController) -> Void) {
    present(LingoLinkSettingsController(context: context))
}

public func presentLingoLinkChatSettings(context: AccountContext, peerKey: String, peerTitle: String, present: @escaping (ViewController) -> Void) {
    present(LingoLinkSettingsController(context: context, peerKey: peerKey, peerTitle: peerTitle))
}

private let languages: [(code: String, name: String)] = [
    ("zh", "简体中文"), ("en", "英语"), ("ja", "日语"), ("ko", "韩语"),
    ("fr", "法语"), ("de", "德语"), ("es", "西班牙语"), ("ru", "俄语")
]

private func languageName(_ code: String) -> String {
    return languages.first(where: { $0.code == code })?.name ?? code.uppercased()
}

private final class LingoLinkSettingsController: ViewController, UITextFieldDelegate {
    private let context: AccountContext
    private let client: LingoLinkTranslationService
    private let peerKey: String?
    private let peerTitle: String
    private let scroll = UIScrollView()
    private let sections = UIStackView()
    private let email = UITextField()
    private let password = UITextField()
    private let status = UILabel()
    private let login = UIButton(type: .system)
    private let register = UIButton(type: .system)
    private var observing: Disposable?
    private var busy = false
    private var formStartedAt = Date()
    private var theme: PresentationThemeList { self.context.sharedContext.currentPresentationData.with { $0 }.theme.list }

    init(context: AccountContext, peerKey: String? = nil, peerTitle: String = "") {
        self.context = context
        self.client = LingoLinkTranslationService.forAccount(context)
        self.peerKey = peerKey
        self.peerTitle = peerTitle
        let presentation = context.sharedContext.currentPresentationData.with { $0 }
        super.init(navigationBarPresentationData: NavigationBarPresentationData(presentationData: presentation))
        self.title = peerKey == nil ? "LingoLink 翻译" : "聊天翻译"
        self.navigationItem.backBarButtonItem = UIBarButtonItem(title: presentation.strings.Common_Back, style: .plain, target: nil, action: nil)
    }

    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { self.observing?.dispose() }

    override func loadDisplayNode() {
        self.displayNode = ViewControllerTracingNode()
        self.displayNode.backgroundColor = self.theme.blocksBackgroundColor
        self.scroll.keyboardDismissMode = .interactive
        self.scroll.contentInsetAdjustmentBehavior = .never
        self.scroll.alwaysBounceVertical = true
        self.displayNode.view.addSubview(self.scroll)
        self.sections.axis = .vertical
        self.sections.spacing = 20
        self.sections.translatesAutoresizingMaskIntoConstraints = false
        self.scroll.addSubview(self.sections)
        NSLayoutConstraint.activate([
            self.sections.centerXAnchor.constraint(equalTo: self.scroll.frameLayoutGuide.centerXAnchor),
            self.sections.topAnchor.constraint(equalTo: self.scroll.contentLayoutGuide.topAnchor, constant: 20),
            self.sections.bottomAnchor.constraint(equalTo: self.scroll.contentLayoutGuide.bottomAnchor, constant: -24),
            self.sections.widthAnchor.constraint(lessThanOrEqualToConstant: 600),
            self.sections.widthAnchor.constraint(lessThanOrEqualTo: self.scroll.frameLayoutGuide.widthAnchor, constant: -32),
            self.scroll.contentLayoutGuide.widthAnchor.constraint(equalTo: self.scroll.frameLayoutGuide.widthAnchor)
        ])
        let width = self.sections.widthAnchor.constraint(equalTo: self.scroll.frameLayoutGuide.widthAnchor, constant: -32)
        width.priority = .defaultHigh
        width.isActive = true
        self.configureCredentials()
        self.observing = (self.client.settingsSignal |> deliverOnMainQueue).startStrict(next: { [weak self] preferences in
            self?.render(preferences)
        })
        self.displayNodeDidLoad()
    }

    override func containerLayoutUpdated(_ layout: ContainerViewLayout, transition: ContainedViewLayoutTransition) {
        super.containerLayoutUpdated(layout, transition: transition)
        let top = self.navigationLayout(layout: layout).navigationFrame.maxY
        let bottom = layout.insets(options: [.input]).bottom
        self.scroll.frame = CGRect(x: layout.safeInsets.left, y: top, width: max(0, layout.size.width - layout.safeInsets.left - layout.safeInsets.right), height: max(0, layout.size.height - top - bottom))
        if self.email.isFirstResponder || self.password.isFirstResponder {
            let field = self.email.isFirstResponder ? self.email : self.password
            self.scroll.scrollRectToVisible(field.convert(field.bounds, to: self.scroll).insetBy(dx: 0, dy: -12), animated: false)
        }
    }

    private func label(_ text: String, style: UIFont.TextStyle = .body, color: UIColor? = nil) -> UILabel {
        let label = UILabel()
        label.text = text
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color ?? self.theme.itemPrimaryTextColor
        return label
    }

    private func section(_ title: String?, rows: [UIView], footer: String? = nil) {
        let group = UIStackView()
        group.axis = .vertical
        group.spacing = 7
        if let title {
            let header = self.label(title, style: .footnote, color: self.theme.sectionHeaderTextColor)
            header.accessibilityTraits.insert(.header)
            group.addArrangedSubview(self.inset(header))
        }
        let card = UIStackView()
        card.axis = .vertical
        card.backgroundColor = self.theme.itemBlocksBackgroundColor
        card.layer.cornerRadius = 12
        card.layer.cornerCurve = .continuous
        card.clipsToBounds = true
        for (index, row) in rows.enumerated() {
            if index > 0 {
                let line = UIView()
                line.backgroundColor = self.theme.itemBlocksSeparatorColor
                line.heightAnchor.constraint(equalToConstant: UIScreenPixel).isActive = true
                card.addArrangedSubview(self.inset(line, trailing: 0))
            }
            card.addArrangedSubview(row)
        }
        group.addArrangedSubview(card)
        if let footer {
            group.addArrangedSubview(self.inset(self.label(footer, style: .footnote, color: self.theme.freeTextColor)))
        }
        self.sections.addArrangedSubview(group)
    }

    private func inset(_ child: UIView, trailing: CGFloat = 16) -> UIView {
        let view = UIView()
        child.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(child)
        NSLayoutConstraint.activate([
            child.topAnchor.constraint(equalTo: view.topAnchor),
            child.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            child.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 16),
            child.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -trailing)
        ])
        return view
    }

    private func row(_ title: String, value: String? = nil, action: Selector? = nil, toggle: UISwitch? = nil) -> UIView {
        let line = UIStackView()
        line.axis = .horizontal
        line.alignment = .center
        line.spacing = 10
        line.isLayoutMarginsRelativeArrangement = true
        line.directionalLayoutMargins = NSDirectionalEdgeInsets(top: 11, leading: 16, bottom: 11, trailing: 16)
        line.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        let name = self.label(title)
        line.addArrangedSubview(name)
        if let toggle {
            name.isAccessibilityElement = false
            toggle.accessibilityLabel = title
            toggle.setContentCompressionResistancePriority(.required, for: .horizontal)
            line.addArrangedSubview(toggle)
        }
        if let value {
            let detail = self.label(value, color: self.theme.itemSecondaryTextColor)
            detail.textAlignment = .right
            detail.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            detail.setContentHuggingPriority(.required, for: .horizontal)
            line.addArrangedSubview(detail)
        }
        guard let action else { return line }
        let chevron = UIImageView(image: UIImage(systemName: "chevron.forward", withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)))
        chevron.tintColor = self.theme.disclosureArrowColor
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        chevron.setContentCompressionResistancePriority(.required, for: .horizontal)
        line.addArrangedSubview(chevron)
        let control = UIButton(type: .custom)
        control.accessibilityLabel = title
        control.accessibilityValue = value
        control.addTarget(self, action: action, for: .touchUpInside)
        line.isUserInteractionEnabled = false
        line.translatesAutoresizingMaskIntoConstraints = false
        control.addSubview(line)
        NSLayoutConstraint.activate([
            line.leadingAnchor.constraint(equalTo: control.leadingAnchor),
            line.trailingAnchor.constraint(equalTo: control.trailingAnchor),
            line.topAnchor.constraint(equalTo: control.topAnchor),
            line.bottomAnchor.constraint(equalTo: control.bottomAnchor)
        ])
        return control
    }

    private func render(_ preferences: LingoLinkPreferences?) {
        for view in self.sections.arrangedSubviews { view.removeFromSuperview() }
        if let peerKey {
            let title = self.label(self.peerTitle.isEmpty ? "当前聊天" : self.peerTitle, style: .title2)
            title.accessibilityTraits.insert(.header)
            self.sections.addArrangedSubview(self.inset(title))
            let toggle = UISwitch()
            toggle.onTintColor = self.theme.itemSwitchColors.positiveColor
            toggle.isOn = preferences?.enabled.contains(peerKey) == true
            toggle.isEnabled = preferences != nil
            toggle.addTarget(self, action: #selector(self.toggleChat(_:)), for: .valueChanged)
            let detail = preferences == nil ? "登录 LingoLink 后即可为这个聊天开启翻译。" : (toggle.isOn ? "发出的文字会先翻译再发送。聊天记录中的原文和译文会显示在同一个气泡里。" : "此聊天按原文收发，其他聊天的设置不受影响。")
            self.section(nil, rows: [self.row("双向自动翻译", toggle: toggle)], footer: detail)
        } else if let preferences {
            self.section("账号", rows: [self.row("LingoLink", value: "已登录"), self.row("已开启的聊天", value: "\(preferences.enabled.count) 个")], footer: "打开聊天，点右上角的翻译图标，单独开启或关闭双向翻译。")
        } else {
            self.formStartedAt = Date()
            self.section("LingoLink 账号", rows: [self.inset(self.email), self.inset(self.password)])
            self.sections.addArrangedSubview(self.status)
            self.sections.addArrangedSubview(self.login)
            self.sections.addArrangedSubview(self.register)
        }
        if let preferences {
            let reading = self.peerKey.flatMap { preferences.readingOverrides[$0] }
            let sending = self.peerKey.flatMap { preferences.sendingOverrides[$0] }
            func display(_ overrideCode: String?, _ fallback: String) -> String {
                let name = languageName(overrideCode ?? fallback)
                return self.peerKey != nil && overrideCode == nil ? "默认 · \(name)" : name
            }
            self.section(self.peerKey == nil ? "默认语言" : "此聊天的语言", rows: [
                self.row("阅读语言", value: display(reading, preferences.reading), action: #selector(self.chooseReading(_:))),
                self.row("发送语言", value: display(sending, preferences.sending), action: #selector(self.chooseSending(_:)))
            ], footer: self.peerKey == nil ? "阅读语言用于查看收到和已发送的消息。单独指定了语言的聊天会保留原有选择。" : "阅读语言用于查看双方的聊天记录。发送语言是对方收到的语言。")
        }
        if self.peerKey != nil {
            self.section(nil, rows: [self.row(preferences == nil ? "登录或注册 LingoLink" : "账号与默认语言", action: #selector(self.openAccount))])
        } else if preferences != nil {
            let button = UIButton(type: .system)
            self.configureButton(button, title: "退出 LingoLink", color: self.theme.itemDestructiveColor, action: #selector(self.logout))
            self.section(nil, rows: [button])
        }
    }

    @objc private func openAccount() {
        self.push(LingoLinkSettingsController(context: self.context))
    }

    @objc private func toggleChat(_ sender: UISwitch) {
        guard let key = self.peerKey else { return }
        self.client.updateSettings { preferences in
            if sender.isOn { preferences.enabled.insert(key) } else { preferences.enabled.remove(key) }
        }
    }

    @objc private func chooseReading(_ sender: UIButton) { self.chooseLanguage(sender, reading: true) }
    @objc private func chooseSending(_ sender: UIButton) { self.chooseLanguage(sender, reading: false) }

    private func chooseLanguage(_ sender: UIButton, reading: Bool) {
        guard let settings = self.client.settings else { return }
        let current: String?
        if let peerKey {
            current = reading ? settings.readingOverrides[peerKey] : settings.sendingOverrides[peerKey]
        } else {
            current = reading ? settings.reading : settings.sending
        }
        let sheet = UIAlertController(title: reading ? "阅读语言" : "发送语言", message: self.peerKey == nil ? "默认语言" : "仅此聊天", preferredStyle: .actionSheet)
        let session = self.client.sessionId
        var options: [(String, String?)] = languages.map { ($0.name, $0.code) }
        if self.peerKey != nil {
            options.insert(("跟随默认 · " + languageName(reading ? settings.reading : settings.sending), nil), at: 0)
        }
        for (title, code) in options {
            sheet.addAction(UIAlertAction(title: current == code ? "✓  " + title : title, style: .default, handler: { [weak self] _ in
                guard let self, session == self.client.sessionId else { return }
                self.client.updateSettings { preferences in
                    if let key = self.peerKey {
                        if reading { preferences.readingOverrides[key] = code } else { preferences.sendingOverrides[key] = code }
                    } else if let code {
                        if reading { preferences.reading = code } else { preferences.sending = code }
                    }
                }
            }))
        }
        sheet.addAction(UIAlertAction(title: self.context.sharedContext.currentPresentationData.with { $0 }.strings.Common_Cancel, style: .cancel))
        sheet.popoverPresentationController?.sourceView = sender
        sheet.popoverPresentationController?.sourceRect = sender.bounds
        sheet.overrideUserInterfaceStyle = self.context.sharedContext.currentPresentationData.with { $0 }.theme.overallDarkAppearance ? .dark : .light
        self.present(sheet, animated: true)
    }

    private func configureButton(_ button: UIButton, title: String, color: UIColor, action: Selector) {
        button.setTitle(title, for: .normal)
        button.setTitleColor(color, for: .normal)
        button.titleLabel?.font = .preferredFont(forTextStyle: .headline)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.heightAnchor.constraint(greaterThanOrEqualToConstant: 48).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
    }

    private func configureCredentials() {
        for field in [self.email, self.password] {
            let title = field === self.email ? "邮箱" : "密码"
            field.attributedPlaceholder = NSAttributedString(string: title, attributes: [.foregroundColor: self.theme.itemPlaceholderTextColor])
            field.accessibilityLabel = title
            field.font = .preferredFont(forTextStyle: .body)
            field.adjustsFontForContentSizeCategory = true
            field.textColor = self.theme.itemPrimaryTextColor
            field.tintColor = self.theme.itemAccentColor
            field.autocapitalizationType = .none
            field.autocorrectionType = .no
            field.delegate = self
            field.heightAnchor.constraint(greaterThanOrEqualToConstant: 50).isActive = true
        }
        self.email.keyboardType = .emailAddress
        self.email.textContentType = .username
        self.email.returnKeyType = .next
        self.email.clearButtonMode = .whileEditing
        self.password.textContentType = .password
        self.password.isSecureTextEntry = true
        self.password.returnKeyType = .done
        self.status.font = .preferredFont(forTextStyle: .footnote)
        self.status.adjustsFontForContentSizeCategory = true
        self.status.textColor = self.theme.freeTextColor
        self.status.text = "使用现有 LingoLink 账号登录，或填写邮箱和至少 10 位密码注册。"
        self.status.numberOfLines = 0
        self.configureButton(self.login, title: "登录", color: self.theme.itemCheckColors.foregroundColor, action: #selector(self.signIn))
        self.login.backgroundColor = self.theme.itemCheckColors.fillColor
        self.login.layer.cornerRadius = 12
        self.configureButton(self.register, title: "注册新账号", color: self.theme.itemAccentColor, action: #selector(self.signUp))
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField === self.email { self.password.becomeFirstResponder() } else { self.signIn() }
        return true
    }

    @objc private func signIn() { self.authenticate(registering: false) }
    @objc private func signUp() { self.authenticate(registering: true) }

    private func setBusy(_ busy: Bool) {
        self.busy = busy
        for control in [self.email, self.password, self.login, self.register] as [UIControl] {
            control.isEnabled = !busy
            control.alpha = busy ? 0.55 : 1
        }
    }

    private func authenticate(registering: Bool) {
        guard !self.busy, !self.client.isSignedIn else { return }
        self.view.endEditing(true)
        let email = self.email.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let password = self.password.text ?? ""
        guard !email.isEmpty, !password.isEmpty, !registering || password.count >= 10 else {
            self.status.textColor = self.theme.freeTextErrorColor
            self.status.text = registering ? "请输入邮箱和至少 10 位密码。" : "请输入邮箱和密码。"
            return
        }
        self.setBusy(true)
        self.status.textColor = self.theme.freeTextColor
        self.status.text = registering ? "正在创建账号…" : "正在登录…"
        self.client.authenticate(email: email, password: password, register: registering, formStartedAt: self.formStartedAt) { [weak self] result in
            guard let self else { return }
            self.setBusy(false)
            switch result {
            case .success:
                self.password.text = nil
                self.status.text = self.client.isSignedIn ? nil : "注册已提交，请按邮箱提示完成验证后登录。"
            case let .failure(error):
                self.status.textColor = self.theme.freeTextErrorColor
                self.status.text = error.localizedDescription
            }
        }
    }

    @objc private func logout() {
        let alert = UIAlertController(title: "退出 LingoLink？", message: "自动翻译将暂停，重新登录此账号可恢复聊天设置。", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: self.context.sharedContext.currentPresentationData.with { $0 }.strings.Common_Cancel, style: .cancel))
        alert.addAction(UIAlertAction(title: "退出登录", style: .destructive, handler: { [weak self] _ in
            guard let self else { return }
            do {
                try self.client.logout()
                self.password.text = nil
                self.status.text = "已退出 LingoLink。"
                self.status.textColor = self.theme.freeTextColor
            } catch {
                let failure = UIAlertController(title: "未能退出登录", message: error.localizedDescription, preferredStyle: .alert)
                failure.addAction(UIAlertAction(title: "好", style: .default))
                self.present(failure, animated: true)
            }
        }))
        self.present(alert, animated: true)
    }
}
