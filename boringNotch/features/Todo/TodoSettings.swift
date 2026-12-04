//
//  TodoSettings.swift
//  Islet · 待办清单
//
//  设置页的待办分区。
//

import SwiftUI
import Defaults

struct TodoSettings: View {
    @Default(.enableTodo) private var enableTodo
    @Default(.todoShowInNotch) private var showInNotch

    @ObservedObject private var todoManager = TodoManager.shared

    var body: some View {
        Form {
            Section {
                Defaults.Toggle(key: .enableTodo) {
                    Text("Enable to-do list")
                }
                Defaults.Toggle(key: .todoShowInNotch) {
                    Text("Show the next item in the notch")
                }
                .disabled(!enableTodo)
            } header: {
                Text("To-do")
            } footer: {
                Text("Items are stored locally on this Mac and never leave your device.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section {
                if todoManager.items.isEmpty {
                    Text("No items yet. Add them from the notch panel.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(todoManager.items) { item in
                        HStack(spacing: 8) {
                            Button {
                                todoManager.toggle(item)
                            } label: {
                                Image(systemName: item.isCompleted ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(item.isCompleted ? .green : .secondary)
                            }
                            .buttonStyle(.plain)

                            Text(item.title)
                                .strikethrough(item.isCompleted)
                                .foregroundStyle(item.isCompleted ? .secondary : .primary)

                            Spacer()

                            Button {
                                todoManager.delete(item)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } header: {
                Text("Items")
            } footer: {
                if todoManager.items.contains(where: \.isCompleted) {
                    Button("Clear completed") {
                        todoManager.clearCompleted()
                    }
                }
            }
        }
        .navigationTitle("To-do")
        .onChange(of: enableTodo) { _, _ in
            NotificationCenter.default.post(name: .expandedSizeChanged, object: nil)
        }
    }
}
