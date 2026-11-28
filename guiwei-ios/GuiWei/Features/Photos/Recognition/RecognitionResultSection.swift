import SwiftUI

struct RecognitionResultSection: View {
    let photo: Photo
    let saved: Item?
    let suggestion: Suggestion?
    let status: AIStatus?
    let edit: () -> Void
    let analyze: () -> Void
    let detect: () -> Void

    var body: some View {
        Section("识别与入库") {
            if let itemId = saved?.id ?? photo.itemId {
                NavigationLink(saved.map { "\($0.name) 已入库" } ?? "查看关联物品", value: Route.item(itemId))
            } else {
                Button("编辑并入库", systemImage: "archivebox") { edit() }
            }
            Button(suggestion == nil ? "AI 识别" : "重新识别", systemImage: "sparkles") {
                analyze()
            }
            .disabled(status?.vision?.configured == false)
            Button("多物品识别", systemImage: "square.grid.2x2") { detect() }
                .disabled(status?.detection?.installed == false)
            if status?.vision?.configured == false {
                Text("视觉模型未配置，可手动填写并入库。").font(.footnote).foregroundStyle(.secondary)
            }
            if let suggestion {
                if !suggestion.name.isEmpty { LabeledContent("识别名称", value: suggestion.name) }
                if !suggestion.description.isEmpty { Text(suggestion.description).font(.footnote).textSelection(.enabled) }
                if let location = suggestion.locationHint, !location.isEmpty { LabeledContent("建议位置", value: location) }
                if let confidence = suggestion.confidence { LabeledContent("置信度", value: confidence.formatted(.percent.precision(.fractionLength(0)))) }
            }
        }
    }
}
