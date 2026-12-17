import SwiftUI

struct NicknameEditorSheet: View {
    let initialNickname: String?
    let onSave: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draftText: String
    @FocusState private var isFocused: Bool

    init(initialNickname: String?, onSave: @escaping (String?) -> Void) {
        self.initialNickname = initialNickname
        self.onSave = onSave
        _draftText = State(initialValue: DisplayNameResolver.sanitizeNickname(initialNickname) ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("取消") { dismiss() }
                    .font(.subheadline)
                    .foregroundStyle(LuminousTheme.muted)
                Spacer()
                Text("昵称")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(LuminousTheme.ink)
                Spacer()
                Button("完成") {
                    onSave(DisplayNameResolver.sanitizeNickname(draftText))
                    dismiss()
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(LuminousTheme.ink)
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, 20)
            .padding(.bottom, 24)

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    TextField("未有名姓", text: $draftText)
                        .font(.body)
                        .foregroundStyle(LuminousTheme.ink)
                        .focused($isFocused)
                        .submitLabel(.done)
                        .onSubmit {
                            onSave(DisplayNameResolver.sanitizeNickname(draftText))
                            dismiss()
                        }
                        .onChange(of: draftText) { _, newValue in
                            if newValue.count > 24 {
                                draftText = String(newValue.prefix(24))
                            }
                        }

                    if !draftText.isEmpty {
                        Button {
                            draftText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 16))
                                .foregroundStyle(LuminousTheme.muted)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("清空输入")
                    }
                }
                Rectangle()
                    .fill(LuminousTheme.divider)
                    .frame(height: 0.8)
            }
            .padding(.horizontal, LuminousSpacing.large)

            if DisplayNameResolver.sanitizeNickname(initialNickname) != nil {
                Button("清除昵称") {
                    onSave(nil)
                    dismiss()
                }
                .font(.subheadline)
                .foregroundStyle(LuminousTheme.muted)
                .padding(.top, 28)
            }

            Spacer(minLength: 0)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .presentationDetents([.fraction(0.36)])
        .presentationDragIndicator(.visible)
        .onAppear { isFocused = true }
    }
}

struct BirthdayPickerSheet: View {
    let initialYear: Int?
    let initialMonth: Int?
    let initialDay: Int?
    let initialShare: Bool
    let isPaired: Bool
    let onSave: (Int?, Int?, Int?, Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var selectedYear: Int
    @State private var selectedMonth: Int
    @State private var selectedDay: Int
    @State private var shareBirthday: Bool

    private static let currentYear: Int = max(2026, Calendar(identifier: .gregorian).component(.year, from: Date()))
    private static let yearRange = 1920...currentYear

    private var hasExistingBirthday: Bool {
        initialMonth != nil && initialDay != nil &&
            DisplayNameResolver.isValidBirthday(year: initialYear, month: initialMonth!, day: initialDay!)
    }

    init(
        initialYear: Int? = nil,
        initialMonth: Int?,
        initialDay: Int?,
        initialShare: Bool,
        isPaired: Bool,
        onSave: @escaping (Int?, Int?, Int?, Bool) -> Void
    ) {
        self.initialYear = initialYear
        self.initialMonth = initialMonth
        self.initialDay = initialDay
        self.initialShare = initialShare
        self.isPaired = isPaired
        self.onSave = onSave
        let defaultYear = (initialYear != nil && Self.yearRange.contains(initialYear!)) ? initialYear! : 1995
        let defaultMonth = (initialMonth != nil && (1...12).contains(initialMonth!)) ? initialMonth! : 7
        let maxDay = DisplayNameResolver.daysInMonth(defaultMonth, year: defaultYear)
        let defaultDay = (initialDay != nil && (1...maxDay).contains(initialDay!)) ? initialDay! : min(24, maxDay)
        _selectedYear = State(initialValue: defaultYear)
        _selectedMonth = State(initialValue: defaultMonth)
        _selectedDay = State(initialValue: defaultDay)
        _shareBirthday = State(initialValue: initialShare)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("取消") { dismiss() }
                    .font(.subheadline)
                    .foregroundStyle(LuminousTheme.muted)
                Spacer()
                Text("生日")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(LuminousTheme.ink)
                Spacer()
                Button("完成") {
                    let clampedDay = min(selectedDay, DisplayNameResolver.daysInMonth(selectedMonth, year: selectedYear))
                    onSave(selectedYear, selectedMonth, clampedDay, isPaired ? shareBirthday : false)
                    dismiss()
                }
                .font(.subheadline.weight(.medium))
                .foregroundStyle(LuminousTheme.ink)
            }
            .padding(.horizontal, LuminousSpacing.large)
            .padding(.top, 20)
            .padding(.bottom, 8)

            HStack(spacing: 0) {
                Picker("年份", selection: $selectedYear) {
                    ForEach(Self.yearRange, id: \.self) { year in
                        Text("\(String(year)) 年")
                            .font(.body.monospacedDigit())
                            .foregroundStyle(LuminousTheme.ink)
                            .tag(year)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .onChange(of: selectedYear) { _, newYear in
                    let maxDay = DisplayNameResolver.daysInMonth(selectedMonth, year: newYear)
                    if selectedDay > maxDay {
                        selectedDay = maxDay
                    }
                }

                Picker("月份", selection: $selectedMonth) {
                    ForEach(1...12, id: \.self) { month in
                        Text(String(format: "%02d 月", month))
                            .font(.body.monospacedDigit())
                            .foregroundStyle(LuminousTheme.ink)
                            .tag(month)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
                .onChange(of: selectedMonth) { _, newMonth in
                    let maxDay = DisplayNameResolver.daysInMonth(newMonth, year: selectedYear)
                    if selectedDay > maxDay {
                        selectedDay = maxDay
                    }
                }

                Picker("日期", selection: $selectedDay) {
                    ForEach(1...DisplayNameResolver.daysInMonth(selectedMonth, year: selectedYear), id: \.self) { day in
                        Text(String(format: "%02d 日", day))
                            .font(.body.monospacedDigit())
                            .foregroundStyle(LuminousTheme.ink)
                            .tag(day)
                    }
                }
                .pickerStyle(.wheel)
                .frame(maxWidth: .infinity)
            }
            .frame(height: 156)
            .padding(.horizontal, LuminousSpacing.large)

            if isPaired {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(LuminousTheme.divider)
                        .frame(height: 0.8)
                        .padding(.bottom, 12)
                    Toggle(isOn: $shareBirthday) {
                        Text("与对方共享生日")
                            .font(.subheadline)
                            .foregroundStyle(LuminousTheme.ink)
                    }
                    .tint(LuminousTheme.forest)
                }
                .padding(.horizontal, LuminousSpacing.large)
                .padding(.top, 8)
            }

            if hasExistingBirthday {
                Button("清除生日") {
                    onSave(nil, nil, nil, false)
                    dismiss()
                }
                .font(.subheadline)
                .foregroundStyle(LuminousTheme.muted)
                .padding(.top, 16)
                .padding(.bottom, 12)
            }

            Spacer(minLength: 0)
        }
        .background(LuminousTheme.paper.ignoresSafeArea())
        .presentationDetents([.fraction(isPaired ? 0.44 : 0.38)])
        .presentationDragIndicator(.visible)
    }
}
