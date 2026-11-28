import SwiftUI

struct PageControls: View {
    @Binding var page: Int
    @Binding var pageSize: Int
    var total: Int
    var sizes = [20, 50, 100]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                pageSizeMenu
                Spacer(minLength: 12)
                pageButtons
            }
            VStack(alignment: .leading, spacing: 4) {
                pageSizeMenu
                pageButtons
            }
        }
        .buttonStyle(.borderless)
        .font(.footnote)
    }

    private var pageSizeMenu: some View {
        Menu {
            Picker("每页条数", selection: $pageSize) {
                ForEach(sizes, id: \.self) { Text("每页 \($0) 条").tag($0) }
            }
        } label: {
            Label("共 \(total) 条", systemImage: "line.3.horizontal.decrease")
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var pageButtons: some View {
        HStack {
            Button { page -= 1 } label: {
                Image(systemName: "chevron.left").frame(minWidth: 44, minHeight: 44)
            }
                .disabled(page <= 1).accessibilityLabel("上一页")
            Text("\(page) / \(max(1, (total + pageSize - 1) / pageSize))")
                .foregroundStyle(.secondary).monospacedDigit()
            Button { page += 1 } label: {
                Image(systemName: "chevron.right").frame(minWidth: 44, minHeight: 44)
            }
                .disabled(page * pageSize >= total).accessibilityLabel("下一页")
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}
