//
//  TodoView.swift
//  Islet · 待办清单
//
//  待办清单的刘海内展示与展开面板。
//

import SwiftUI
import Defaults

/// 收起状态的待办视图（显示最近一条未完成事项）。
struct TodoCompactView: View {
    @ObservedObject var todoManager: TodoManager = .shared

    var body: some View {
        if let item = todoManager.currentItem {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.gray)
                Text(item.title)
                    .font(.system(size: 11))
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
        }
    }
}

/// 展开状态的待办面板。
struct TodoPanelView: View {
    @ObservedObject var todoManager: TodoManager = .shared
    @State private var newTitle: String = ""
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("To-do")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white)
                Spacer()
                Text("\(todoManager.pendingCount) pending")
                    .font(.system(size: 9))
                    .foregroundStyle(.gray)
            }

            HStack(spacing: 5) {
                TextField("", text: $newTitle)
                    .textFieldStyle(.roundedBorder)
                    .focused($inputFocused)
                    .onSubmit(addItem)
                Button(action: addItem) {
                    Image(systemName: "plus")
                }
                .buttonStyle(.borderless)
                .disabled(newTitle.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            if todoManager.items.isEmpty {
                Text("Nothing to do. Add your first item above.")
                    .font(.system(size: 10))
                    .foregroundStyle(.gray)
                    .padding(.top, 1)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(todoManager.items) { item in
                            TodoRow(item: item)
                        }
                    }
                }
                .frame(maxHeight: 120)
            }

            if todoManager.items.contains(where: \.isCompleted) {
                Button("Clear completed") {
                    todoManager.clearCompleted()
                }
                .buttonStyle(.borderless)
                .font(.system(size: 10))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func addItem() {
        todoManager.add(title: newTitle)
        newTitle = ""
        inputFocused = true
    }
}

/// 单条待办。
struct TodoRow: View {
    @ObservedObject var todoManager: TodoManager = .shared
    let item: TodoItem

    var body: some View {
        HStack(spacing: 6) {
            Button {
                todoManager.toggle(item)
            } label: {
                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(item.isCompleted ? .green : .gray)
            }
            .buttonStyle(.plain)

            Text(item.title)
                .font(.subheadline)
                .foregroundStyle(item.isCompleted ? .gray : .white)
                .strikethrough(item.isCompleted)
                .lineLimit(1)

            Spacer(minLength: 0)

            Button {
                todoManager.delete(item)
            } label: {
                Image(systemName: "xmark")
                    .font(.caption)
                    .foregroundStyle(.gray)
            }
            .buttonStyle(.plain)
        }
    }
}
