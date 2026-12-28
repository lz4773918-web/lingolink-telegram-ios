import UIKit
import Display
import AccountContext
import SwiftSignalKit

public final class LingoLinkResultController: ViewController {
    private let original: String
    private let translated: String
    private let canCopy: Bool
    private let textView = UITextView()

    public init(context: AccountContext, original: String, translated: String, canCopy: Bool) {
        self.original = original; self.translated = translated; self.canCopy = canCopy
        super.init(navigationBarPresentationData: nil)
        self.title = "LingoLink 翻译"
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override public func loadDisplayNode() {
        self.displayNode = ViewControllerTracingNode()
        self.displayNode.backgroundColor = UIColor.systemBackground
        textView.translatesAutoresizingMaskIntoConstraints = false
        textView.isEditable = false; textView.alwaysBounceVertical = true
        textView.text = "原文\n\(original)\n\n译文\n\(translated)"
        textView.font = UIFont.preferredFont(forTextStyle: .body)
        self.displayNode.view.addSubview(textView)
        NSLayoutConstraint.activate([
            textView.leadingAnchor.constraint(equalTo: self.displayNode.view.safeAreaLayoutGuide.leadingAnchor, constant: 16),
            textView.trailingAnchor.constraint(equalTo: self.displayNode.view.safeAreaLayoutGuide.trailingAnchor, constant: -16),
            textView.topAnchor.constraint(equalTo: self.displayNode.view.safeAreaLayoutGuide.topAnchor, constant: 16),
            textView.bottomAnchor.constraint(equalTo: self.displayNode.view.safeAreaLayoutGuide.bottomAnchor, constant: -16)
        ])
    }
}
