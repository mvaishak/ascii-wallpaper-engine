import SwiftUI

struct LoginItemSettings: View {
    let loginItem: LoginItem

    var body: some View {
        Toggle("Open at Login", isOn: Binding(
            get: { loginItem.isRequested },
            set: loginItem.setEnabled
        ))
        .onAppear(perform: loginItem.refresh)

        if loginItem.status == .requiresApproval {
            Button("Review Login Items in System Settings", action: loginItem.openSystemSettings)
        }
        if let errorMessage = loginItem.errorMessage {
            Text(errorMessage)
                .foregroundStyle(.secondary)
                .font(.callout)
        }
    }
}
