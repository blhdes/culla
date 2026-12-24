#if CULLA_SANDBOX
import LinkPresentation
import UIKit

// The pieces of iOS that Culla opens and that would show, or send, something real.

// MARK: - The share menu

// iOS's own lists real people and apps, so one stray tap could send something.
// This one only says what would be shared.

nonisolated enum UIActivity { struct ActivityType: Hashable { let rawValue: String } }

protocol UIActivityItemSource: AnyObject {
    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivity.ActivityType?) -> Any?
    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivity.ActivityType?) -> String
    func activityViewControllerLinkMetadata(_ activityViewController: UIActivityViewController) -> LPLinkMetadata?
}

final class UIActivityViewController: UIViewController {
    private let items: [Any]
    init(activityItems: [Any], applicationActivities: [Any]?) {
        items = activityItems
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { nil }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        let label = UILabel()
        label.numberOfLines = 0
        label.textAlignment = .center
        label.accessibilityIdentifier = "sandbox.share.title"
        label.text = items.map { item in
            if let file = item as? URL { return file.lastPathComponent }
            guard let source = item as? any UIActivityItemSource else { return "\(item)" }
            return source.activityViewControllerLinkMetadata(self)?.title ?? "(sin título)"
        }.joined(separator: "\n")
        let close = UIButton(type: .system, primaryAction: UIAction(title: "Cerrar") { [weak self] _ in self?.dismiss(animated: true) })
        close.accessibilityIdentifier = "sandbox.share.close"
        let stack = UIStackView(arrangedSubviews: [label, close])
        stack.axis = .vertical
        stack.spacing = 24
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.centerXAnchor.constraint(equalTo: view.centerXAnchor), stack.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualTo: view.widthAnchor, constant: -48),
        ])
    }
}

// MARK: - The photo picker

// Apple's shows the real photos even without permission. This one lists the
// pretend ones: the burst first, then one with sixty photos around it.

nonisolated struct PHPickerFilter { static let images = PHPickerFilter() }

struct PHPickerConfiguration {
    var selectionLimit = 1
    var filter: PHPickerFilter?
    init(photoLibrary: PHPhotoLibrary) {}
}

struct PHPickerResult { let assetIdentifier: String? }

protocol PHPickerViewControllerDelegate: AnyObject {
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult])
}

final class PHPickerViewController: UITableViewController {
    weak var delegate: (any PHPickerViewControllerDelegate)?
    private let photos: [SandboxLibrary.Photo]

    init(configuration: PHPickerConfiguration) {
        let images = SandboxLibrary.shared.read { $0.photos.values.filter { !$0.isVideo && !$0.isHidden } }
        let burst = images.filter { $0.id.hasPrefix("rafaga") }.sorted { $0.id < $1.id }
        let busy = images.filter { $0.id == "feria-30" }
        let others = images.filter { !$0.id.hasPrefix("rafaga") && $0.id != "feria-30" }.sorted { $0.date > $1.date }
        photos = Array((burst + busy + others).prefix(60))
        super.init(style: .plain)
    }
    required init?(coder: NSCoder) { nil }

    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { photos.count }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let photo = photos[indexPath.row]
        var content = UIListContentConfiguration.cell()
        content.text = photo.id
        content.image = SandboxPicture.image(for: photo, fitting: CGSize(width: 90, height: 120))
        content.imageProperties.maximumSize = CGSize(width: 45, height: 60)
        let cell = UITableViewCell()
        cell.contentConfiguration = content
        cell.accessibilityIdentifier = "sandbox.pick.\(photo.id)"
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        delegate?.picker(self, didFinishPicking: [PHPickerResult(assetIdentifier: photos[indexPath.row].id)])
    }
}

// MARK: - Apple's "rate this app"

/// It would cover the screen in the middle of a check.
enum AppStore {
    static func requestReview(in scene: UIWindowScene) { print("[sandbox] Culla would ask for a review here") }
}
#endif
