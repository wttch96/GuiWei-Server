import SwiftUI

struct LocationFields: View {
    let rooms: [Room]
    let containers: [Container]
    @Binding var room: Int?
    @Binding var container: Int?
    var topLabel = "直接放在房间"

    var body: some View {
        Picker("房间", selection: Binding(get: { room }, set: { id in
            if room != id {
                room = id
                container = nil
            }
        })) {
            Text("请选择房间").tag(nil as Int?)
            ForEach(rooms) { Text($0.name).tag(Optional($0.id)) }
        }
        let available = containers.filter { $0.roomId == room }
        Picker("容器", selection: $container) {
            Text(topLabel).tag(nil as Int?)
            ForEach(available) { Text(Container.path(for: $0, in: available)).tag(Optional($0.id)) }
        }
        .disabled(room == nil)
    }
}
