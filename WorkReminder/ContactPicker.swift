import SwiftUI
import Contacts
import ContactsUI
import UIKit

/// 系统通讯录选择器：把手机联系人直接带入档案
struct ContactPickerView: UIViewControllerRepresentable {
    var onPick: (CNContact) -> Void

    func makeUIViewController(context: Context) -> CNContactPickerViewController {
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0")
        return picker
    }

    func updateUIViewController(_ uiViewController: CNContactPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }

    final class Coordinator: NSObject, CNContactPickerDelegate {
        let onPick: (CNContact) -> Void

        init(onPick: @escaping (CNContact) -> Void) {
            self.onPick = onPick
        }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contact: CNContact) {
            onPick(contact)
        }
    }
}

enum ContactImport {
    static func fullName(_ contact: CNContact) -> String {
        let formatted = CNContactFormatter.string(from: contact, style: .fullName) ?? ""
        if !formatted.trimmed.isEmpty { return formatted.trimmed }
        let combined = (contact.familyName + contact.givenName).trimmed
        return combined.isEmpty ? "未命名联系人" : combined
    }

    static func phone(_ contact: CNContact) -> String {
        guard let raw = contact.phoneNumbers.first?.value.stringValue else { return "" }
        let allowed = CharacterSet(charactersIn: "0123456789+")
        return String(raw.unicodeScalars.filter { allowed.contains($0) })
    }

    static func organization(_ contact: CNContact) -> String {
        contact.organizationName.trimmed
    }
}

/// 联系人快捷动作：电话、复制微信号、打开微信
enum ContactActions {
    static func call(_ phone: String) {
        let cleaned = String(phone.filter { "0123456789+".contains($0) })
        guard !cleaned.isEmpty, let url = URL(string: "tel://\(cleaned)") else { return }
        UIApplication.shared.open(url)
    }

    static func copyWeChat(_ id: String) {
        UIPasteboard.general.string = id
    }

    static func openWeChat(_ id: String) {
        if !id.trimmed.isEmpty { UIPasteboard.general.string = id.trimmed }
        if let url = URL(string: "weixin://"), UIApplication.shared.canOpenURL(url) {
            UIApplication.shared.open(url)
        }
    }
}
