import SwiftUI

struct NativeMarkdown: View {
    @Environment(\.guiWeiPalette) private var palette
    let text: String

    private struct Block: Identifiable {
        let id: Int
        let intents: [PresentationIntent.Kind]
        var table: Int?
        var row: Int?
        var text = AttributedString()
    }

    private var blocks: [Block] {
        guard let attributed = try? AttributedString(markdown: text) else {
            return [Block(id: 0, intents: [], text: AttributedString(text))]
        }
        var blocks: [Block] = []
        for run in attributed.runs {
            let intents = run.presentationIntent?.components ?? []
            let id = intents.first?.identity ?? 0
            if blocks.last?.id != id {
                let table = intents.first { component in
                    if case .table = component.kind { true } else { false }
                }?.identity
                let row = intents.first { component in
                    switch component.kind {
                    case .tableHeaderRow, .tableRow: true
                    default: false
                    }
                }?.identity
                blocks.append(Block(id: id, intents: intents.map(\.kind), table: table, row: row))
            }
            var span = AttributedString(attributed[run.range])
            span.presentationIntent = nil
            blocks[blocks.count - 1].text.append(span)
        }
        return blocks
    }

    var body: some View {
        let document = blocks
        let tables = Dictionary(grouping: document.filter { $0.table != nil }, by: { $0.table })
        VStack(alignment: .leading, spacing: 8) {
            ForEach(document) { block in
                if let table = block.table, let cells = tables[table] {
                    if cells.first?.id == block.id { renderTable(cells) }
                } else {
                    render(block)
                }
            }
        }
        .environment(\.openURL, OpenURLAction { url in
            ["https", "http", "mailto"].contains(url.scheme?.lowercased() ?? "") ? .systemAction : .discarded
        })
    }

    @ViewBuilder private func render(_ block: Block) -> some View {
        switch block.intents.first {
        case .header(let level):
            Text(block.text).font(level == 1 ? .title3.bold() : .headline)
        case .codeBlock:
            ScrollView(.horizontal) {
                Text(block.text).font(.caption.monospaced()).padding(10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.accent.opacity(0.10), in: .rect(cornerRadius: 8))
        case .thematicBreak:
            Divider()
        default:
            paragraph(block)
        }
    }

    private func renderTable(_ cells: [Block]) -> some View {
        let rows = Dictionary(grouping: cells, by: { $0.row ?? 0 })
        return ScrollView(.horizontal) {
            Grid(alignment: .topLeading, horizontalSpacing: 1, verticalSpacing: 1) {
                ForEach(rows.keys.sorted(), id: \.self) { key in
                    GridRow {
                        ForEach(rows[key] ?? []) { cell in
                            let isHeader = cell.intents.contains { intent in
                                if case .tableHeaderRow = intent { true } else { false }
                            }
                            Text(cell.text)
                                .font(isHeader ? .footnote.weight(.semibold) : .footnote)
                                .padding(8)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .background(isHeader ? palette.accent.opacity(0.15) : Color(uiColor: .secondarySystemGroupedBackground))
                        }
                    }
                }
            }
            .background(palette.accent.opacity(0.12))
            .clipShape(.rect(cornerRadius: 7))
        }
    }

    private func paragraph(_ block: Block) -> some View {
        var bullet: String?
        var quote = false
        var ordered = false
        var indent = 0
        for intent in block.intents.reversed() {
            switch intent {
            case .orderedList: ordered = true; indent += 1
            case .unorderedList: ordered = false; indent += 1
            case .listItem(let ordinal): bullet = ordered ? "\(ordinal)." : "•"
            case .blockQuote: quote = true
            default: break
            }
        }
        return HStack(alignment: .top, spacing: 7) {
            if quote {
                Capsule().fill(palette.accent.opacity(0.5)).frame(width: 3)
            }
            if let bullet { Text(bullet).font(.subheadline).foregroundStyle(.secondary) }
            Text(block.text).font(.subheadline)
        }
        .padding(.leading, CGFloat(max(0, indent - 1) * 12))
        .fixedSize(horizontal: false, vertical: true)
    }
}
