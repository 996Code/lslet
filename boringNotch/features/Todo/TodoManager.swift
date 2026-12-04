//
//  TodoManager.swift
//  Islet · 待办清单
//
//  轻量待办清单的存储与操作。数据保存在 Defaults（与基座的偏好存储风格一致）。
//

import Foundation
import Combine
import Defaults

/// 一条待办事项。
struct TodoItem: Codable, Equatable, Identifiable, Defaults.Serializable {
    let id: UUID
    var title: String
    var isCompleted: Bool
    var createdAt: Date

    init(id: UUID = UUID(), title: String, isCompleted: Bool = false, createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.createdAt = createdAt
    }
}

@MainActor
final class TodoManager: ObservableObject {

    static let shared = TodoManager()

    @Published private(set) var items: [TodoItem] = []

    private init() {
        items = Defaults[.todoItems]
    }

    /// 未完成的事项数量。
    var pendingCount: Int {
        items.filter { !$0.isCompleted }.count
    }

    /// 最近一条未完成的事项（刘海收起时显示）。
    var currentItem: TodoItem? {
        items
            .filter { !$0.isCompleted }
            .sorted { $0.createdAt < $1.createdAt }
            .first
    }

    // MARK: - 操作

    /// 新增待办。
    func add(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        items.append(TodoItem(title: trimmed))
        persist()
    }

    /// 删除待办。
    func delete(_ item: TodoItem) {
        items.removeAll { $0.id == item.id }
        persist()
    }

    /// 删除指定位置的待办。
    func delete(at offsets: IndexSet, in list: [TodoItem]) {
        let ids = offsets.map { list[$0].id }
        items.removeAll { ids.contains($0.id) }
        persist()
    }

    /// 切换完成状态。
    func toggle(_ item: TodoItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].isCompleted.toggle()
        persist()
    }

    /// 重命名。
    func rename(_ item: TodoItem, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index].title = trimmed
        persist()
    }

    /// 清除所有已完成的事项。
    func clearCompleted() {
        items.removeAll { $0.isCompleted }
        persist()
    }

    private func persist() {
        Defaults[.todoItems] = items
    }
}
