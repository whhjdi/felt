import SwiftUI

struct DictionaryView: View {
  @Environment(\.feltPalette) private var palette
  let model: Model
  @State private var newFrom = ""
  @State private var newTo = ""
  @State private var sample = ""
  @State private var filter = ""
  @State private var editingID: UUID?
  @State private var editFrom = ""
  @State private var editTo = ""
  @FocusState private var testing: Bool
  @FocusState private var finding: Bool
  @FocusState private var addField: AddField?
  private enum AddField { case from, to }

  private var filteredTerms: [Term] {
    let query = filter.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !query.isEmpty else { return model.library.terms }
    return model.library.terms.filter {
      $0.from.localizedCaseInsensitiveContains(query)
        || $0.to.localizedCaseInsensitiveContains(query)
    }
  }

  private func addTerm() {
    do {
      if try model.library.saveTerm(from: newFrom, to: newTo, editing: nil) {
        model.message("已添加词条")
        filter = ""
        newFrom = ""
        newTo = ""
        addField = .from
      }
    } catch {
      model.message(error.rawValue)
    }
  }

  private func beginEdit(_ term: Term) {
    editingID = term.id
    editFrom = term.from
    editTo = term.to
  }

  private func commitEdit() {
    guard let id = editingID else { return }
    do {
      if try model.library.saveTerm(from: editFrom, to: editTo, editing: id) {
        model.message("已更新词条")
        editingID = nil
      }
    } catch {
      model.message(error.rawValue)
    }
  }

  private struct Example: Identifiable {
    let from: String
    let to: String
    let sentence: String
    var id: String { from }
  }

  private let examples = [
    Example(from: "派森", to: "Python", sentence: "用派森写个脚本。"),
    Example(from: "艾欧艾斯", to: "iOS", sentence: "今天发布了艾欧艾斯版本。"),
  ]

  private var canFillExample: Bool {
    (newFrom.isEmpty && newTo.isEmpty && sample.isEmpty)
      || examples.contains { $0.from == newFrom && $0.to == newTo && $0.sentence == sample }
  }

  var body: some View {
    let terms = filteredTerms
    VStack(spacing: 0) {
      HStack(spacing: 10) {
        Text("个人词典").font(.system(size: 23, weight: .semibold))
        Spacer()
        if !model.library.terms.isEmpty { search }
      }
      .padding(.top, 24).frame(height: 86)
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment: .leading, spacing: 20) {
            composer.id("composer")
            if model.library.terms.isEmpty {
              exampleList
            } else {
              VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                  Text(filter.isEmpty ? "我的词条" : "搜索结果")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.ink)
                  Text("\(terms.count) 条").monospacedDigit()
                  Spacer()
                  Text("双击词条编辑")
                }.font(.system(size: 12)).foregroundStyle(palette.muted)
                  .padding(.horizontal, 2)
                if terms.isEmpty {
                  VStack(spacing: 10) {
                    Text("没有匹配的词条").foregroundStyle(palette.muted)
                    Button("清除搜索") { filter = "" }.buttonStyle(FeltActionStyle())
                  }.frame(maxWidth: .infinity).padding(.vertical, 28)
                } else {
                  LazyVStack(spacing: 0) {
                    ForEach(terms) { term in
                      termRow(term)
                      if term.id != terms.last?.id { divider }
                    }
                  }.panel(radius: 15)
                }
              }
            }
          }
          .padding(.top, 6).padding(.bottom, 26)
        }
        .onChange(of: filter) { proxy.scrollTo("composer", anchor: .top) }
        .onChange(of: addField) { if addField != nil { proxy.scrollTo("composer", anchor: .top) } }
      }
    }
    .frame(maxWidth: 740).padding(.horizontal, 28)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .onReceive(NotificationCenter.default.publisher(for: .findFeltTerm)) { _ in
      if model.library.terms.isEmpty { addField = .from } else { finding = true }
    }
  }

  private var search: some View {
    HStack(spacing: 7) {
      Image(systemName: "magnifyingglass").foregroundStyle(palette.muted)
      TextField("搜索词条", text: $filter)
        .focused($finding)
        .onExitCommand {
          filter = ""
          finding = false
        }
        .textFieldStyle(.plain)
      if !filter.isEmpty {
        Button {
          filter = ""
        } label: {
          Image(systemName: "xmark.circle.fill")
        }
        .buttonStyle(.plain).foregroundStyle(palette.muted).accessibilityLabel("清除搜索")
      } else if !finding {
        Text("⌘F").font(.system(size: 11.5)).foregroundStyle(palette.muted)
      }
    }
    .font(.system(size: 12.5)).padding(.horizontal, 10).frame(width: 188, height: 32)
    .background(palette.card, in: RoundedRectangle(cornerRadius: 8))
    .overlay(
      RoundedRectangle(cornerRadius: 8).strokeBorder(finding ? palette.accent : palette.rule))
  }

  private var composer: some View {
    VStack(spacing: 0) {
      HStack(alignment: .bottom, spacing: 10) {
        termInput("识别到的词", "例如，派森", $newFrom, .from)
        Image(systemName: "arrow.right").foregroundStyle(palette.accent).frame(height: 36)
        termInput("替换为", "例如，Python", $newTo, .to)
        Button(action: addTerm) {
          Label("添加", systemImage: "plus").fixedSize()
        }.buttonStyle(FeltActionStyle(primary: true)).padding(.bottom, 3)
          .disabled(
            newFrom.trimmingCharacters(in: .whitespaces).isEmpty
              || newTo.trimmingCharacters(in: .whitespaces).isEmpty)
      }.padding(18)
      Rectangle().fill(palette.rule).frame(height: 1)
      tester
    }.panel(radius: 16)
  }

  private var divider: some View {
    Rectangle().fill(palette.rule).frame(height: 1).padding(.horizontal, 18)
  }

  private var exampleList: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("试试示例").font(.system(size: 14, weight: .semibold))
        Spacer()
        Text("填入后，点击「添加」才会保存").font(.system(size: 12)).foregroundStyle(palette.muted)
      }.padding(.horizontal, 2)
      VStack(spacing: 0) {
        ForEach(examples) { item in
          HStack(spacing: 12) {
            pair(item.from, item.to)
            Button("填入示例") {
              newFrom = item.from
              newTo = item.to
              sample = item.sentence
            }.buttonStyle(FeltActionStyle()).disabled(!canFillExample)
          }.padding(.horizontal, 18).frame(height: 52)
          if item.id != examples.last?.id { divider }
        }
      }.panel(radius: 15)
    }
  }

  private func pair(_ from: String, _ to: String) -> some View {
    Group {
      Text(from).foregroundStyle(palette.muted).frame(maxWidth: .infinity, alignment: .leading)
      Image(systemName: "arrow.right").font(.system(size: 11, weight: .medium)).foregroundStyle(
        palette.muted)
      Text(to).fontWeight(.medium).foregroundStyle(palette.accent)
        .frame(maxWidth: .infinity, alignment: .leading)
    }.font(.system(size: 13.5))
  }

  private func termInput(
    _ title: String, _ prompt: String, _ value: Binding<String>, _ field: AddField
  ) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      Text(title).font(.system(size: 13, weight: .medium))
      TextField(prompt, text: value)
        .focused($addField, equals: field)
        .accessibilityLabel(title)
        .onSubmit { if field == .from { addField = .to } else { addTerm() } }
        .textFieldStyle(.plain).font(.system(size: 13.5))
        .padding(.horizontal, 12).frame(height: 36)
        .background(palette.field.opacity(0.75), in: RoundedRectangle(cornerRadius: 9))
        .overlay(
          RoundedRectangle(cornerRadius: 9).strokeBorder(
            addField == field ? palette.accent : palette.rule))
    }
  }

  // Match the saved rules, replacing the edited version only in this preview.
  private var tester: some View {
    let draft = editingID == nil ? try? model.library.validatedTerm(from: newFrom, to: newTo) : nil
    let edit = editingID.flatMap {
      try? model.library.validatedTerm(from: editFrom, to: editTo, editing: $0)
    }
    let terms =
      model.library.terms.map { term in
        if let edit, term.id == edit.id { return edit }
        return term
      } + (draft.map { [$0] } ?? [])
    return VStack(alignment: .leading, spacing: 11) {
      HStack(spacing: 7) {
        Image(systemName: "text.badge.checkmark").foregroundStyle(palette.accent)
        Text("测试替换").fontWeight(.medium)
        Spacer()
        Text(edit != nil ? "预览正在编辑的词条" : draft != nil ? "包含上方的新词条" : "仅在本机预览，不保存例句")
          .font(.system(size: 12)).foregroundStyle(palette.muted)
      }
      HStack(spacing: 8) {
        TextField("输入一句话，查看替换结果", text: $sample)
          .textFieldStyle(.plain).focused($testing)
        if !sample.isEmpty {
          Button {
            sample = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }
          .buttonStyle(.plain).foregroundStyle(palette.muted).accessibilityLabel("清空测试文字")
        }
      }
      .padding(.horizontal, 12).frame(height: 35)
      .background(palette.card, in: RoundedRectangle(cornerRadius: 9))
      .overlay(
        RoundedRectangle(cornerRadius: 9).strokeBorder(testing ? palette.accent : palette.rule))
      if !sample.isEmpty {
        let output = terms.replacing(in: sample)
        HStack(alignment: .firstTextBaseline, spacing: 9) {
          Image(systemName: "arrow.turn.down.right").foregroundStyle(palette.accent)
          Text(output == sample ? "没有匹配的词条" : output)
            .foregroundStyle(output == sample ? palette.muted : palette.ink)
            .textSelection(.enabled).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
        }.padding(.leading, 4)
      }
    }
    .font(.system(size: 13.5)).padding(.horizontal, 18).padding(.vertical, 16)
    .background(palette.track)
  }

  @ViewBuilder private func termRow(_ term: Term) -> some View {
    if editingID == term.id {
      HStack(spacing: 10) {
        TextField("识别词", text: $editFrom)
          .textFieldStyle(.plain)
          .padding(.horizontal, 8)
          .frame(height: 30)
          .background(palette.field, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(palette.accent))
        Image(systemName: "arrow.right")
          .font(.system(size: 11))
          .foregroundStyle(palette.accent)
        TextField("替换词", text: $editTo)
          .textFieldStyle(.plain)
          .padding(.horizontal, 8)
          .frame(height: 30)
          .background(palette.field, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
          .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(palette.accent)
          )
          .onSubmit(commitEdit)
        Button("保存", action: commitEdit)
          .buttonStyle(FeltActionStyle(primary: true))
        Button("取消") { editingID = nil }
          .buttonStyle(FeltActionStyle())
      }
      .font(.system(size: 13.5))
      .padding(.horizontal, 18)
      .padding(.vertical, 11)
      .background(palette.track)
    } else {
      HStack(spacing: 12) {
        pair(term.from, term.to)
        HStack(spacing: 4) {
          Button {
            beginEdit(term)
          } label: {
            Image(systemName: "pencil").frame(width: 26, height: 26)
          }.help("编辑词条")
          Button {
            model.library.remove(term)
            if editingID == term.id { editingID = nil }
          } label: {
            Image(systemName: "trash").frame(width: 26, height: 26)
          }.help("删除词条")
        }
        .buttonStyle(QuietButton())
        .foregroundStyle(palette.muted)
        .font(.system(size: 12))
      }
      .font(.system(size: 13.5))
      .padding(.horizontal, 18)
      .padding(.vertical, 13)
      .contentShape(Rectangle())
      .onTapGesture(count: 2) { beginEdit(term) }
    }
  }
}

extension Notification.Name {
  static let findFeltTerm = Notification.Name("findFeltTerm")
}
