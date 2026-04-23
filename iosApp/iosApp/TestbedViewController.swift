import UIKit
import MessengerTransport
import Combine

class TestbedViewController: UIViewController {
    private var messenger: MessengerInteractor?
    private var currentDeployment: Deployment?
    private var cancellables = Set<AnyCancellable>()
    private var pendingFreshSessionStart = false
    private var pendingConnectAfterFetch = false
    private var renderedMessageIds = Set<String>()
    private var messageContainers = [String: UIStackView]()
    private var messageMetaLabels = [String: UILabel]()
    private var messageContentStacks = [String: UIStackView]()
    private var cardActions = [ObjectIdentifier: ButtonResponse]()

    private let scrollView = UIScrollView()
    private let content = UIStackView()
    private let messageScrollView = UIScrollView()
    private let messageListStack = UIStackView()
    private let customAttributesView = UITextView()
    private let transportLogView = UITextView()

    private lazy var defaultDeployment: Deployment = {
        (try? Deployment()) ?? Deployment(deploymentId: "", domain: Deployment.defaultDomain)
    }()

    private lazy var deploymentIdField = Self.makeTextField(
        placeholder: "Deployment ID",
        text: defaultDeployment.deploymentId
    )
    private lazy var domainField = Self.makeTextField(
        placeholder: "Domain",
        text: defaultDeployment.domain
    )
    private lazy var messageField = Self.makeTextField(
        placeholder: "Message text",
        text: ""
    )

    private let statusLabel = UILabel()
    private let detailLabel = UILabel()

    private lazy var fetchConfigButton = Self.makeButton(title: "Fetch Config", target: self, action: #selector(fetchConfigTapped))
    private lazy var connectButton = Self.makeButton(title: "Connect", target: self, action: #selector(connectTapped))
    private lazy var disconnectButton = Self.makeButton(title: "Disconnect", target: self, action: #selector(disconnectTapped))
    private lazy var sendButton = Self.makeButton(title: "Send", target: self, action: #selector(sendTapped))
    private lazy var clearLogButton = Self.makeButton(title: "Clear Log", target: self, action: #selector(clearLogTapped))

    override func viewDidLoad() {
        super.viewDidLoad()

        title = "Messenger Transport Logger"
        view.backgroundColor = .systemBackground
        navigationController?.navigationBar.prefersLargeTitles = true

        configureViews()
        layoutViews()
        updateStatus("Idle", detail: "Default region is apse-2 (mypurecloud.com.au).")
        appendTransportLog("Ready. Replace the deployment ID and tap Connect.")
    }

    private func configureViews() {
        scrollView.translatesAutoresizingMaskIntoConstraints = false

        content.translatesAutoresizingMaskIntoConstraints = false
        content.axis = .vertical
        content.spacing = 12
        content.alignment = .fill
        content.isLayoutMarginsRelativeArrangement = true
        content.directionalLayoutMargins = .init(top: 16, leading: 16, bottom: 24, trailing: 16)

        statusLabel.font = .preferredFont(forTextStyle: .headline)
        statusLabel.numberOfLines = 0

        detailLabel.font = .preferredFont(forTextStyle: .subheadline)
        detailLabel.textColor = .secondaryLabel
        detailLabel.numberOfLines = 0

        customAttributesView.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
        customAttributesView.backgroundColor = .secondarySystemBackground
        customAttributesView.layer.cornerRadius = 10
        customAttributesView.textContainerInset = .init(top: 12, left: 12, bottom: 12, right: 12)
        customAttributesView.text = "customerTier=gold\nsource=ios-testbed"
        customAttributesView.heightAnchor.constraint(greaterThanOrEqualToConstant: 90).isActive = true

        messageScrollView.translatesAutoresizingMaskIntoConstraints = false
        messageScrollView.backgroundColor = .secondarySystemBackground
        messageScrollView.layer.cornerRadius = 10
        messageScrollView.alwaysBounceVertical = true
        messageScrollView.heightAnchor.constraint(greaterThanOrEqualToConstant: 260).isActive = true

        messageListStack.translatesAutoresizingMaskIntoConstraints = false
        messageListStack.axis = .vertical
        messageListStack.spacing = 10
        messageListStack.alignment = .fill
        messageListStack.isLayoutMarginsRelativeArrangement = true
        messageListStack.directionalLayoutMargins = .init(top: 12, leading: 12, bottom: 12, trailing: 12)
        messageScrollView.addSubview(messageListStack)

        NSLayoutConstraint.activate([
            messageListStack.topAnchor.constraint(equalTo: messageScrollView.contentLayoutGuide.topAnchor),
            messageListStack.leadingAnchor.constraint(equalTo: messageScrollView.contentLayoutGuide.leadingAnchor),
            messageListStack.trailingAnchor.constraint(equalTo: messageScrollView.contentLayoutGuide.trailingAnchor),
            messageListStack.bottomAnchor.constraint(equalTo: messageScrollView.contentLayoutGuide.bottomAnchor),
            messageListStack.widthAnchor.constraint(equalTo: messageScrollView.frameLayoutGuide.widthAnchor)
        ])

        transportLogView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        transportLogView.isEditable = false
        transportLogView.backgroundColor = .secondarySystemBackground
        transportLogView.layer.cornerRadius = 10
        transportLogView.textContainerInset = .init(top: 12, left: 12, bottom: 12, right: 12)
        transportLogView.heightAnchor.constraint(greaterThanOrEqualToConstant: 260).isActive = true

        deploymentIdField.delegate = self
        domainField.delegate = self
        messageField.delegate = self

        let fieldStack = UIStackView(arrangedSubviews: [
            labeledRow(title: "Deployment ID", view: deploymentIdField),
            labeledRow(title: "Domain", view: domainField),
            labeledRow(title: "Message", view: messageField),
            labeledRow(title: "Custom Attributes", view: customAttributesView)
        ])
        fieldStack.axis = .vertical
        fieldStack.spacing = 10

        let buttonRowOne = UIStackView(arrangedSubviews: [fetchConfigButton, connectButton, disconnectButton])
        buttonRowOne.axis = .horizontal
        buttonRowOne.spacing = 8
        buttonRowOne.distribution = .fillEqually

        let buttonRowTwo = UIStackView(arrangedSubviews: [sendButton, clearLogButton])
        buttonRowTwo.axis = .horizontal
        buttonRowTwo.spacing = 8
        buttonRowTwo.distribution = .fillEqually

        let transcriptHeader = makeSectionLabel(title: "Messages")
        let transportHeader = makeSectionLabel(title: "Transport Log")

        content.addArrangedSubview(statusLabel)
        content.addArrangedSubview(detailLabel)
        content.addArrangedSubview(fieldStack)
        content.addArrangedSubview(buttonRowOne)
        content.addArrangedSubview(buttonRowTwo)
        content.addArrangedSubview(transcriptHeader)
        content.addArrangedSubview(messageScrollView)
        content.addArrangedSubview(transportHeader)
        content.addArrangedSubview(transportLogView)
    }

    private func layoutViews() {
        view.addSubview(scrollView)
        scrollView.addSubview(content)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            content.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            content.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scrollView.frameLayoutGuide.widthAnchor)
        ])
    }

    @objc private func fetchConfigTapped() {
        do {
            let deployment = try deploymentFromFields()
            ensureMessenger(for: deployment, forceRebuild: true)
            appendTransportLog("Fetching deployment config for \(deployment.deploymentId) @ \(deployment.domain)")
            messenger?.fetchDeployment { [weak self] config, error in
                DispatchQueue.main.async {
                    if let error {
                        self?.appendTransportLog("Deployment config fetch failed: \(error.localizedDescription)")
                    } else {
                        self?.appendTransportLog("Deployment config: \(String(describing: config))")
                    }
                }
            }
        } catch {
            appendTransportLog("Cannot fetch deployment config: \(error.localizedDescription)")
        }
    }

    @objc private func connectTapped() {
        do {
            let deployment = try deploymentFromFields()
            ensureMessenger(for: deployment, forceRebuild: true)
            messenger?.removeToken()
            messenger?.removeAuthRefreshToken()
            let customAttributes = parseCustomAttributes()
            if !customAttributes.isEmpty {
                let didStore = messenger?.addCustomAttributes(customAttributes: customAttributes) ?? false
                appendTransportLog("Staged custom attributes before connect: \(customAttributes)")
                if !didStore {
                    appendTransportLog("Custom attributes were unchanged or rejected by the SDK store.")
                }
            }
            pendingFreshSessionStart = true
            pendingConnectAfterFetch = true
            appendTransportLog("Fetching deployment config before connecting to \(deployment.deploymentId) @ \(deployment.domain) with a fresh session.")
            messenger?.fetchDeployment { [weak self] config, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let error {
                        self.pendingConnectAfterFetch = false
                        self.pendingFreshSessionStart = false
                        self.appendTransportLog("Deployment config fetch failed: \(error.localizedDescription)")
                        return
                    }

                    self.appendTransportLog("Deployment config ready: \(String(describing: config))")

                    guard self.pendingConnectAfterFetch else { return }
                    self.pendingConnectAfterFetch = false

                    do {
                        self.appendTransportLog("Connecting transport.")
                        try self.messenger?.connect()
                    } catch {
                        self.pendingFreshSessionStart = false
                        self.appendTransportLog("Connect failed: \(error.localizedDescription)")
                    }
                }
            }
        } catch {
            pendingConnectAfterFetch = false
            pendingFreshSessionStart = false
            appendTransportLog("Connect failed: \(error.localizedDescription)")
        }
    }

    @objc private func disconnectTapped() {
        pendingConnectAfterFetch = false
        pendingFreshSessionStart = false
        do {
            try messenger?.disconnect()
            appendTransportLog("Disconnect requested.")
        } catch {
            appendTransportLog("Disconnect failed: \(error.localizedDescription)")
        }
    }

    @objc private func sendTapped() {
        let text = messageField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else {
            appendTransportLog("Message text is empty.")
            return
        }

        do {
            let deployment = try deploymentFromFields()
            ensureMessenger(for: deployment)
            try messenger?.sendMessage(text: text)
            appendTransportLog("Sent message: \(text)")
            messageField.text = ""
        } catch {
            appendTransportLog("Send failed: \(error.localizedDescription)")
        }
    }

    @objc private func clearLogTapped() {
        transportLogView.text = ""
        renderedMessageIds.removeAll()
        messageContainers.removeAll()
        messageMetaLabels.removeAll()
        messageContentStacks.removeAll()
        cardActions.removeAll()
        clearArrangedSubviews(in: messageListStack)
        appendTransportLog("Transcript and transport log cleared.")
    }

    private func deploymentFromFields() throws -> Deployment {
        let deploymentId = deploymentIdField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let domain = domainField.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        guard !deploymentId.isEmpty else {
            throw NSError(domain: "MessengerTransportLogger", code: 1, userInfo: [NSLocalizedDescriptionKey: "Deployment ID is required."])
        }

        guard !domain.isEmpty else {
            throw NSError(domain: "MessengerTransportLogger", code: 2, userInfo: [NSLocalizedDescriptionKey: "Domain is required."])
        }

        return Deployment(deploymentId: deploymentId, domain: domain)
    }

    private func parseCustomAttributes() -> [String: String] {
        customAttributesView.text
            .split(whereSeparator: \.isNewline)
            .compactMap { rawLine -> (String, String)? in
                let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !line.isEmpty, !line.hasPrefix("#"), let separator = line.firstIndex(of: "=") else {
                    return nil
                }

                let key = line[..<separator].trimmingCharacters(in: .whitespacesAndNewlines)
                let valueStart = line.index(after: separator)
                let value = line[valueStart...].trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty else { return nil }
                return (key, value)
            }
            .reduce(into: [String: String]()) { result, pair in
                result[pair.0] = pair.1
            }
    }

    private func ensureMessenger(for deployment: Deployment, forceRebuild: Bool = false) {
        if !forceRebuild, currentDeployment == deployment, messenger != nil {
            return
        }

        cancellables.removeAll()
        pendingConnectAfterFetch = false
        pendingFreshSessionStart = false
        renderedMessageIds.removeAll()
        messageContainers.removeAll()
        messageMetaLabels.removeAll()
        messageContentStacks.removeAll()
        cardActions.removeAll()
        clearArrangedSubviews(in: messageListStack)
        messenger = MessengerInteractor(deployment: deployment)
        currentDeployment = deployment
        bindMessenger()
        updateStatus("Configured", detail: "\(deployment.deploymentId) @ \(deployment.domain)")
        appendTransportLog("Transport reconfigured.")
    }

    private func bindMessenger() {
        guard let messenger else { return }

        messenger.stateChangeSubject
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updateWithStateChange($0) }
            .store(in: &cancellables)

        messenger.messageEventSubject
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updateWithMessageEvent($0) }
            .store(in: &cancellables)

        messenger.eventSubject
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.updateWithEvent($0) }
            .store(in: &cancellables)
    }

    private func updateWithStateChange(_ stateChange: StateChange) {
        updateStatus("\(stateChange.newState)", detail: "Previous: \(stateChange.oldState)")
        appendTransportLog("STATE \(stateChange.oldState) -> \(stateChange.newState)")

        guard pendingFreshSessionStart else { return }
        guard String(describing: stateChange.newState).lowercased().contains("configured") else { return }

        let stateDescription = String(describing: stateChange.newState).lowercased()
        pendingFreshSessionStart = false

        if stateDescription.contains("newsession=true") {
            appendTransportLog("Fresh session established.")
            return
        }

        if stateDescription.contains("readonly") {
            do {
                try messenger?.newChat()
                appendTransportLog("Fresh chat requested.")
            } catch {
                appendTransportLog("Fresh chat request failed: \(error.localizedDescription)")
            }
            return
        }

        appendTransportLog("Configured without explicit new session flag; using current session.")
    }

    private func updateWithMessageEvent(_ messageEvent: MessageEvent) {
        appendTransportLog("MESSAGE \(String(describing: messageEvent))")

        if let inserted = messageEvent as? MessageEvent.MessageInserted {
            renderMessageIfNeeded(inserted.message)
        } else if let cardMessage = messageEvent as? MessageEvent.CardMessageReceived {
            renderMessageIfNeeded(cardMessage.message)
        } else if let quickReply = messageEvent as? MessageEvent.QuickReplyReceived {
            renderMessageIfNeeded(quickReply.message)
        } else if let updated = messageEvent as? MessageEvent.MessageUpdated {
            renderMessageUpdate(updated.message)
        } else if let history = messageEvent as? MessageEvent.HistoryFetched {
            history.messages.forEach { renderMessageIfNeeded($0) }
        }
    }

    private func updateWithEvent(_ event: Event) {
        appendTransportLog("EVENT \(String(describing: event))")
    }

    private func updateStatus(_ status: String, detail: String) {
        statusLabel.text = "Status: \(status)"
        detailLabel.text = detail
    }

    private func appendTransportLog(_ line: String) {
        let timestamp = Self.timestampFormatter.string(from: Date())
        let nextLine = "[\(timestamp)] \(line)"
        if transportLogView.text.isEmpty {
            transportLogView.text = nextLine
        } else {
            transportLogView.text.append("\n\(nextLine)")
        }
        let bottom = NSRange(location: max(transportLogView.text.count - 1, 0), length: 1)
        transportLogView.scrollRangeToVisible(bottom)
    }

    private func renderMessageIfNeeded(_ message: Message) {
        guard !renderedMessageIds.contains(message.id) else { return }
        renderedMessageIds.insert(message.id)
        appendMessageView(for: message, prefix: nil)
    }

    private func renderMessageUpdate(_ message: Message) {
        appendMessageView(for: message, prefix: nil)
    }

    private func participantName(for message: Message) -> String {
        if let name = message.from.name, !name.isEmpty {
            return name
        }
        let entity = String(describing: message.from.originatingEntity).lowercased()
        if entity.contains("bot") {
            return "Bot"
        }
        if entity.contains("human") {
            return "Agent"
        }
        return "Agent"
    }

    private func isCustomerMessage(_ message: Message) -> Bool {
        String(describing: message.direction).lowercased().contains("inbound")
    }

    private func formattedBody(for message: Message) -> String {
        var parts = [String]()

        if let text = message.text, !text.isEmpty {
            parts.append(text)
        }

        if !message.cards.isEmpty {
            let cards = message.cards.map { card in
                let description = card.description_.isEmpty ? "" : " - \(card.description_)"
                return "[Card] \(card.title)\(description)"
            }
            parts.append(contentsOf: cards)
        }

        if !message.quickReplies.isEmpty {
            let replies = message.quickReplies.map(\.text).joined(separator: ", ")
            parts.append("[Quick replies] \(replies)")
        }

        if !message.attachments.isEmpty {
            parts.append("[Attachments] \(message.attachments.keys.joined(separator: ", "))")
        }

        return parts.isEmpty ? "<empty message>" : parts.joined(separator: "\n")
    }

    private func appendMessageView(for message: Message, prefix: String?) {
        let sender = isCustomerMessage(message) ? "You" : participantName(for: message)
        let container: UIStackView
        let metaLabel: UILabel
        let contentStack: UIStackView

        if let existingContainer = messageContainers[message.id],
           let existingMeta = messageMetaLabels[message.id],
           let existingContent = messageContentStacks[message.id] {
            container = existingContainer
            metaLabel = existingMeta
            contentStack = existingContent
            clearArrangedSubviews(in: contentStack)
        } else {
            container = UIStackView()
            container.axis = .vertical
            container.spacing = 6
            container.alignment = .fill

            metaLabel = UILabel()
            metaLabel.font = .preferredFont(forTextStyle: .caption1)
            metaLabel.textColor = .secondaryLabel
            metaLabel.numberOfLines = 0
            container.addArrangedSubview(metaLabel)

            contentStack = UIStackView()
            contentStack.axis = .vertical
            contentStack.spacing = 8
            contentStack.alignment = .fill
            container.addArrangedSubview(contentStack)

            messageContainers[message.id] = container
            messageMetaLabels[message.id] = metaLabel
            messageContentStacks[message.id] = contentStack
            messageListStack.addArrangedSubview(container)
        }

        let prefixText = prefix.map { "\($0) " } ?? ""
        metaLabel.text = "\(prefixText)\(sender) • \(message.state)"

        if let text = message.text, !text.isEmpty {
            contentStack.addArrangedSubview(makeTextBubble(text: text, outbound: isCustomerMessage(message)))
        }

        for card in message.cards {
            contentStack.addArrangedSubview(makeCardView(card, outbound: isCustomerMessage(message)))
        }

        if !message.quickReplies.isEmpty {
            contentStack.addArrangedSubview(makeQuickRepliesView(message.quickReplies))
        }

        if message.text?.isEmpty != false && message.cards.isEmpty && message.quickReplies.isEmpty {
            contentStack.addArrangedSubview(makeTextBubble(text: formattedBody(for: message), outbound: isCustomerMessage(message)))
        }
        scrollMessagesToBottom()
    }

    private func makeTextBubble(text: String, outbound: Bool) -> UIView {
        let label = UILabel()
        label.numberOfLines = 0
        label.font = .preferredFont(forTextStyle: .body)
        label.text = text
        label.textColor = outbound ? .white : .label

        let bubble = UIView()
        bubble.backgroundColor = outbound ? .systemBlue : .tertiarySystemBackground
        bubble.layer.cornerRadius = 14
        bubble.translatesAutoresizingMaskIntoConstraints = false

        label.translatesAutoresizingMaskIntoConstraints = false
        bubble.addSubview(label)

        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: bubble.topAnchor, constant: 12),
            label.leadingAnchor.constraint(equalTo: bubble.leadingAnchor, constant: 12),
            label.trailingAnchor.constraint(equalTo: bubble.trailingAnchor, constant: -12),
            label.bottomAnchor.constraint(equalTo: bubble.bottomAnchor, constant: -12)
        ])

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.addArrangedSubview(bubble)
        if outbound {
            row.insertArrangedSubview(UIView(), at: 0)
        } else {
            row.addArrangedSubview(UIView())
        }

        bubble.widthAnchor.constraint(lessThanOrEqualTo: row.widthAnchor, multiplier: 0.82).isActive = true
        return row
    }

    private func makeCardView(_ card: Message.Card, outbound: Bool) -> UIView {
        let cardView = UIView()
        cardView.backgroundColor = .systemBackground
        cardView.layer.cornerRadius = 14
        cardView.layer.borderWidth = 1
        cardView.layer.borderColor = UIColor.separator.cgColor

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 10
        stack.translatesAutoresizingMaskIntoConstraints = false
        cardView.addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: cardView.topAnchor, constant: 12),
            stack.leadingAnchor.constraint(equalTo: cardView.leadingAnchor, constant: 12),
            stack.trailingAnchor.constraint(equalTo: cardView.trailingAnchor, constant: -12),
            stack.bottomAnchor.constraint(equalTo: cardView.bottomAnchor, constant: -12)
        ])

        if let imageUrlString = card.imageUrl, !imageUrlString.isEmpty, let imageUrl = URL(string: imageUrlString) {
            let imageView = UIImageView()
            imageView.contentMode = .scaleAspectFill
            imageView.clipsToBounds = true
            imageView.backgroundColor = .secondarySystemBackground
            imageView.layer.cornerRadius = 10
            imageView.heightAnchor.constraint(equalToConstant: 180).isActive = true
            stack.addArrangedSubview(imageView)
            loadImage(from: imageUrl, into: imageView)
        }

        if !card.title.isEmpty {
            let titleLabel = UILabel()
            titleLabel.font = .preferredFont(forTextStyle: .headline)
            titleLabel.numberOfLines = 0
            titleLabel.text = card.title
            stack.addArrangedSubview(titleLabel)
        }

        if !card.description_.isEmpty {
            let descriptionLabel = UILabel()
            descriptionLabel.font = .preferredFont(forTextStyle: .body)
            descriptionLabel.numberOfLines = 0
            descriptionLabel.textColor = .secondaryLabel
            descriptionLabel.text = card.description_
            stack.addArrangedSubview(descriptionLabel)
        }

        for action in card.actions {
            stack.addArrangedSubview(makeActionButton(for: action))
        }

        if let defaultAction = card.defaultAction {
            stack.addArrangedSubview(makeActionButton(for: defaultAction))
        }

        let row = UIStackView()
        row.axis = .horizontal
        row.alignment = .top
        row.addArrangedSubview(cardView)
        if outbound {
            row.insertArrangedSubview(UIView(), at: 0)
        } else {
            row.addArrangedSubview(UIView())
        }

        cardView.widthAnchor.constraint(lessThanOrEqualTo: row.widthAnchor, multiplier: 0.86).isActive = true
        return row
    }

    private func makeQuickRepliesView(_ replies: [ButtonResponse]) -> UIView {
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8

        let title = UILabel()
        title.font = .preferredFont(forTextStyle: .caption1)
        title.textColor = .secondaryLabel
        title.text = "Quick Replies"
        stack.addArrangedSubview(title)

        for reply in replies {
            let button = Self.makeButton(title: reply.text, target: self, action: #selector(quickReplyTapped(_:)))
            button.contentHorizontalAlignment = .leading
            button.setTitleColor(.white, for: .normal)
            cardActions[ObjectIdentifier(button)] = reply
            stack.addArrangedSubview(button)
        }

        return stack
    }

    private func makeActionButton(for action: ButtonResponse) -> UIButton {
        let button = Self.makeButton(title: action.text, target: self, action: #selector(cardActionTapped(_:)))
        let typeDescription = String(describing: action.type).lowercased()
        if typeDescription.contains("link") {
            button.backgroundColor = .systemIndigo
        } else {
            button.backgroundColor = .systemGreen
        }
        cardActions[ObjectIdentifier(button)] = action
        return button
    }

    @objc private func quickReplyTapped(_ sender: UIButton) {
        guard let action = cardActions[ObjectIdentifier(sender)] else { return }
        do {
            try messenger?.sendQuickReply(buttonResponse: action)
            appendTransportLog("Quick reply sent: \(action.text)")
        } catch {
            appendTransportLog("Quick reply failed: \(error.localizedDescription)")
        }
    }

    @objc private func cardActionTapped(_ sender: UIButton) {
        guard let action = cardActions[ObjectIdentifier(sender)] else { return }
        let typeDescription = String(describing: action.type).lowercased()

        if typeDescription.contains("link"), let url = URL(string: action.payload), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
            appendTransportLog("Opened card link: \(action.payload)")
            return
        }

        do {
            try messenger?.sendCardReply(buttonResponse: action)
            appendTransportLog("Card action sent: \(action.text)")
        } catch {
            appendTransportLog("Card action failed: \(error.localizedDescription)")
        }
    }

    private func loadImage(from url: URL, into imageView: UIImageView) {
        URLSession.shared.dataTask(with: url) { data, _, _ in
            guard let data, let image = UIImage(data: data) else { return }
            DispatchQueue.main.async {
                imageView.image = image
            }
        }.resume()
    }

    private func clearArrangedSubviews(in stackView: UIStackView) {
        for view in stackView.arrangedSubviews {
            stackView.removeArrangedSubview(view)
            view.removeFromSuperview()
        }
    }

    private func scrollMessagesToBottom() {
        view.layoutIfNeeded()
        let bottomY = max(messageScrollView.contentSize.height - messageScrollView.bounds.height, 0)
        messageScrollView.setContentOffset(CGPoint(x: 0, y: bottomY), animated: true)
    }

    private func labeledRow(title: String, view: UIView) -> UIStackView {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .caption1)
        label.textColor = .secondaryLabel
        label.text = title

        let stack = UIStackView(arrangedSubviews: [label, view])
        stack.axis = .vertical
        stack.spacing = 4
        return stack
    }

    private func makeSectionLabel(title: String) -> UILabel {
        let label = UILabel()
        label.font = .preferredFont(forTextStyle: .headline)
        label.text = title
        return label
    }

    private static func makeTextField(placeholder: String, text: String) -> UITextField {
        let field = UITextField()
        field.borderStyle = .roundedRect
        field.placeholder = placeholder
        field.text = text
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.clearButtonMode = .whileEditing
        return field
    }

    private static func makeButton(title: String, target: Any?, action: Selector) -> UIButton {
        let button = UIButton(type: .system)
        button.setTitle(title, for: .normal)
        button.setTitleColor(.white, for: .normal)
        button.backgroundColor = .systemBlue
        button.layer.cornerRadius = 10
        button.contentEdgeInsets = .init(top: 10, left: 12, bottom: 10, right: 12)
        button.addTarget(target, action: action, for: .touchUpInside)
        return button
    }

    private static let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss.SSS"
        return formatter
    }()
}

extension TestbedViewController: UITextFieldDelegate {
    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        if textField == messageField {
            sendTapped()
        } else {
            textField.resignFirstResponder()
        }
        return true
    }
}
