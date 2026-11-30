import SwiftUI

struct WorkspaceStack<Root: View>: View {
    @Binding var path: [Route]
    @ViewBuilder let root: () -> Root

    var body: some View {
        NavigationStack(path: $path) {
            root()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .rooms:
                        RoomsView().navigationTitle("房间")
                    case .search:
                        GlobalSearchView()
                    case .room(let id, let container):
                        RoomView(id: id, initialContainer: container)
                    case .item(let id):
                        ItemDetailView(id: id)
                    case .filteredItems(let category, let tag):
                        ItemsView(filter: ItemFilter(category: category, tag: tag))
                            .navigationTitle("物品")
                    case .photos:
                        PhotosView().navigationTitle("图片库")
                    case .categories:
                        TaxonomyView(kind: .category).navigationTitle("物品分类")
                    case .tags:
                        TaxonomyView(kind: .tag).navigationTitle("标签")
                    case .prompts:
                        PromptListView().navigationTitle("AI 提示词")
                    case .logs:
                        LogsView().navigationTitle("操作日志")
                    }
                }
        }
    }
}
