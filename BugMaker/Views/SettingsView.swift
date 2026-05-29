import SwiftUI

struct SettingsView: View {
    @Bindable var settings: AISettingsStore

    var body: some View {
        Form {
            Section("AI 服务") {
                TextField("服务名称", text: $settings.providerName)
                TextField("Endpoint", text: $settings.endpoint)
                TextField("Model", text: $settings.modelName)
                SecureField("API Key", text: $settings.apiKey)

                HStack {
                    Image(systemName: settings.isReady ? "checkmark.seal" : "exclamationmark.triangle")
                        .foregroundStyle(settings.isReady ? .green : .orange)
                    Text(settings.isReady ? "配置可用" : "请填写 API Key、Endpoint 和 Model")
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
            }

            Section("导入") {
                Toggle("导入图片后自动提取", isOn: $settings.autoExtractOnImport)
                Text("图片会发送给已配置的外部服务；录屏和其他文件只作为原始附件保存。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(20)
        .frame(width: 540)
    }
}
