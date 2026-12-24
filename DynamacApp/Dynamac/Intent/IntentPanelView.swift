//
//  IntentPanelView.swift
//  Intent tab — shared toolbar, then Today/Calendar + Focus on one grid row.
//

import Defaults
import SwiftUI

struct IntentPanelView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject var vm: DynamacViewModel
    @ObservedObject private var board = IntentPlanBoard.shared
    @Default(.dynamacGlassStyle) private var glassStyle
    @Namespace private var modePillNamespace

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            toolbarRow

            HStack(alignment: .top, spacing: 8) {
                listContent
                    .frame(minWidth: 260, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()

                IntentFocusTimer()
                    .frame(width: board.itemSheet == nil && board.mode == .today ? 278 : 188)
                    .frame(maxHeight: .infinity, alignment: .top)
                    // The card changes width with the sheet; animate it in step with the list so neither is clipped
                    // mid-change, and never let the list collapse below the sheet's minimum.
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: board.itemSheet != nil)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: board.mode)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: board.focusActive) { _, active in
            vm.isWorkoutActive = active
            vm.isWorkoutLocked = active
        }
        .onAppear {
            vm.isWorkoutActive = board.focusActive
            vm.isWorkoutLocked = board.focusActive
            board.refreshDay()
            Task { await board.refresh() }
        }
    }

    private var toolbarRow: some View {
        HStack(spacing: 6) {
            modePills
            Spacer(minLength: 4)
            if showLinkedFocusHeader {
                linkedFocusHeader
            }
            if board.itemSheet == nil && (board.showCompleted || board.todos.contains(where: \.done)) { completedToggle }
            if board.itemSheet == nil { addButton }
        }
    }

    private var listContent: some View {
        Group {
            if let sheet = board.itemSheet {
                IntentItemSheet(
                    sheet: sheet,
                    onClose: board.closeItemSheet,
                    panelTint: IntentPalette.todayFill
                )
                .id(String(describing: sheet))
                .transition(.opacity.combined(with: .offset(y: 4)))
            } else if board.listMinimal {
                IntentTodayList(minimal: true)
            } else if board.showCompleted {
                if board.mode == .today {
                    IntentCompletedTodayList()
                } else {
                    IntentCompletedCalendarList()
                }
            } else if board.mode == .today {
                IntentTodayList()
            } else {
                IntentCalendarBands()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: board.itemSheet != nil)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: board.listMinimal)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: board.mode)
    }

    /// Only when focus is tied to an event/todo — avoids a second ticking timer in the toolbar.
    private var showLinkedFocusHeader: Bool {
        board.focusActive && board.linkedItem != nil
    }

    /// Linked event/todo name only — countdown stays solely in the focus card.
    private var linkedFocusHeader: some View {
        Text(board.focusableLabel)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(DynamacChrome.widgetText(for: glassStyle))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .frame(maxWidth: 120, alignment: .trailing)
            .background(
                Capsule()
                    .fill(DynamacChrome.widgetInset(for: glassStyle))
            )
            .accessibilityLabel(board.focusableLabel)
    }

    private var modePills: some View {
        HStack(spacing: 4) {
            ForEach(IntentPlanMode.allCases) { item in
                let selected = board.mode == item && !board.showCompleted
                Button {
                    withAnimation(reduceMotion ? nil : .spring(duration: 0.32, bounce: 0.16)) {
                        board.setMode(item)
                    }
                } label: {
                    Text(item.label)
                        .font(.system(size: selected ? 15 : 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(
                            selected
                                ? DynamacChrome.widgetText(for: glassStyle)
                                : DynamacChrome.widgetMuted(for: glassStyle)
                        )
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background {
                            if selected {
                                Capsule()
                                    .fill(DynamacChrome.widgetInset(for: glassStyle))
                                    .matchedGeometryEffect(id: "intentModePill", in: modePillNamespace)
                            }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private var completedToggle: some View {
        Button { board.toggleCompletedView() } label: {
            Text("Completed").font(.system(size: 11, weight: .medium))
                .foregroundStyle(DynamacChrome.widgetText(for: glassStyle))
                .padding(.horizontal, 9).frame(height: 25)
                .background(RoundedRectangle(cornerRadius: 8).fill(board.showCompleted ? DynamacChrome.widgetInset(for: glassStyle) : Color.clear))
        }.buttonStyle(.plain).accessibilityLabel(board.showCompleted ? "Hide completed tasks" : "Show completed tasks")
    }

    private var addButton: some View {
        Button(action: board.openAddSheet) {
            Image(systemName: "square.and.pencil").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(DynamacChrome.widgetText(for: glassStyle))
                .padding(.horizontal, 10).frame(height: 25)
                .background(RoundedRectangle(cornerRadius: 8).fill(DynamacChrome.widgetInset(for: glassStyle)))
        }.buttonStyle(.plain).accessibilityLabel("New task, to-do or event")
            .help("New task or event (⌘N)")
            .keyboardShortcut("n", modifiers: .command).disabled(board.itemSheet != nil)
    }
}
