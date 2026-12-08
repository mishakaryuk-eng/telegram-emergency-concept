import SwiftUI

struct ChatsLobby: View {
    @ObservedObject var model: Conversation
    let previewingExit: Bool
    let prepareExitWave: (ExitWavePreparation) -> Void
    let beginExitWave: (CGRect) -> Bool
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var query = ""
    @State private var searching = false
    @State private var folder = "All"
    @State private var panel: String?
    @State private var confirmingExit = false
    @State private var finishingExit = false
    @FocusState private var keyboard: Bool
    @AccessibilityFocusState private var exitButtonFocused: Bool
    private static let pinnedNames = ["Sasha", "Ilya", "Studio"]
    private var showingEmergencyChats: Bool { model.emergencyMode && !previewingExit }
    private var showingRestoredChats: Bool {
        if previewingExit { return true }
        guard model.person == .michael, !model.showingAlert, !model.emergencyMode else { return false }
        return model.messages.contains { $0.sender == model.person && $0.point != nil && $0.text == Message.emergency }
    }
    private var canWarmExit: Bool {
        model.peer == nil && !reduceMotion && !confirmingExit && !finishingExit
    }

    private var ordinaryNames: [String] {
        let defaults = Self.pinnedNames + ["Lena", "Design Notes", "Weekend Walks", "Field Recordings", "Saved Messages"]
        let usual = defaults.map { $0 == model.person.name ? "Michael" : $0 }
        let pinned = usual.filter(Self.pinnedNames.contains)
        let unpinned = usual.filter { !Self.pinnedNames.contains($0) }
        let recent = model.allChatsByRecency.filter { !usual.contains($0.name) && !model.dialogue(with: $0).isEmpty }
        return ["Archived Chats"] + pinned + recent.map(\.name) + unpinned
    }

    private var names: [String] {
        let baseline = showingEmergencyChats
            ? model.contacts.filter(model.activeRecipients.contains).map(\.name)
            : ordinaryNames
        return baseline.filter { name in
            let matchesFolder = showingEmergencyChats || folder == "All" ||
                (folder == "Contacts" || folder == "Personal" ? Person(rawValue: name.lowercased()) != nil : ["Studio","Design Notes"].contains(name))
            return matchesFolder && (query.isEmpty || name.localizedCaseInsensitiveContains(query))
        }
    }
    var body: some View {
        ZStack {
            lobby
                .allowsHitTesting(!confirmingExit && !finishingExit)
                .accessibilityHidden(confirmingExit || finishingExit)
            if confirmingExit {
                EmergencyExitConfirmation(cancel: cancelExit, confirm: confirmExit)
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .background(Color.telegramPanel.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: model.emergencyMode) { _, isActive in
            folder = "All"
            query = ""
            searching = false
            keyboard = false
            if isActive { panel = nil } else { confirmingExit = false }
        }
        .sheet(isPresented: Binding(get: { panel != nil }, set: { if !$0 { panel = nil } })) {
            if let panel { auxiliary(panel) }
        }
    }

    private var lobby: some View {
        VStack(spacing: 0) {
            header
            VStack(spacing: 10) {
                search
                if showingEmergencyChats { modeStrip.transition(.opacity) }
                else { folders.transition(.opacity) }
            }.padding(.horizontal, 16).padding(.top, 5).padding(.bottom, 5)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(names, id: \.self) { name in
                        row(name)
                    }
                }
                .padding(.bottom, 90)
            }
            .background(Color.white)
            .overlay(alignment: .bottom) {
                tabBar.padding(.horizontal, 21).padding(.bottom, 1)
            }
        }
    }

    private var header: some View {
        ZStack {
            HStack(spacing: 5) {
                if !showingEmergencyChats {
                    let firstOnTop = showingRestoredChats
                    HStack(spacing: -11) {
                        ForEach([Person.sasha, .ilya, .lena].enumerated(), id: \.element.id) { index, person in
                            Avatar(person: person, size: 23)
                                .padding(1).background(.white, in: Circle())
                                .padding(1.5).background(LinearGradient(colors: [.telegramBlue,Color(rgb: 0x26b470)], startPoint: .bottomLeading,endPoint: .topTrailing),in: Circle())
                                // Telegram iOS StoryPeerListComponent stacks collapsed stories from the left.
                                .zIndex(firstOnTop ? 1000.0 - Double(index) * 0.01 : 0)
                        }
                    }.accessibilityHidden(true)
                }
                Text("Chats").font(.system(size: 20, weight: .semibold))
            }
            HStack {
                Button { panel = "Edit Chats" } label: {
                    Text("Edit").font(.system(size: 17, weight: .medium)).frame(width: 63, height: 43)
                }.buttonStyle(TelegramGlassButtonStyle(shape: Capsule()))
                Spacer()
                if !showingEmergencyChats {
                    Button { panel = "Add Story" } label: { Image(systemName: "plus.circle.dashed").font(.system(size: 22)).frame(width: 43,height: 43) }
                        .buttonStyle(TelegramGlassButtonStyle(shape: Circle())).accessibilityLabel("Add Story")
                    Button { panel = "New Message" } label: {
                        Image(systemName: "square.and.pencil").font(.system(size: 21,weight: .medium))
                            .frame(width: 43,height: 43).foregroundStyle(.white)
                    }.buttonStyle(TelegramGlassButtonStyle(shape: Circle(), tinted: true)).accessibilityLabel("New Message")
                }
            }
        }.padding(.horizontal,16).frame(height:54)
    }
    private var search: some View {
        ZStack {
            Capsule().fill(Color.telegramGrey.opacity(0.13))
            if searching {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.telegramGrey)
                    TextField("Search", text: $query).focused($keyboard)
                    Button("Cancel") { searching = false; query = ""; keyboard = false }
                }.padding(.horizontal,15)
            } else {
                Button { searching = true; keyboard = true } label: {
                    Label("Search",systemImage:"magnifyingglass").font(.system(size:17))
                        .foregroundStyle(Color.telegramGrey).frame(maxWidth:.infinity,maxHeight:.infinity)
                }.buttonStyle(.plain)
            }
        }.frame(height:43)
    }
    private var folders: some View {
        HStack(spacing: 1) {
            ForEach(["All","Contacts","Personal","Work"],id: \.self) { f in
                Button { withAnimation(.snappy) { folder = f } } label: {
                    HStack(spacing: 4) {
                        Text(f).font(.system(size: 15,weight:.medium))
                        if f == "Contacts" { badge("2", color: .telegramBlue, size: 17) }
                    }.frame(maxWidth:.infinity).frame(height:34)
                        .background(folder == f ? Color.telegramGrey.opacity(0.15) : Color.clear,in: Capsule())
                }
            }
        }.padding(.horizontal,4).frame(height:40).buttonStyle(.plain)
            .glassEffect(.regular,in:.capsule)
    }
    private var modeStrip: some View {
        HStack(spacing: 8) {
            Image("IconEmergencyWarning").renderingMode(.template).resizable().scaledToFit()
                .frame(width: 18, height: 18).accessibilityHidden(true)
            Text("Emergency Mode").font(.system(size: 16, weight: .semibold))
            Spacer()
            Button(action: requestExit) {
                // Match the visible size of the report mark while keeping the Telegram artwork.
                Image("IconLeaveMode").renderingMode(.template).resizable().scaledToFit()
                    .frame(width: 27, height: 27)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Exit Emergency Mode")
            .accessibilityIdentifier("end-mode")
            .accessibilityFocused($exitButtonFocused)
        }
        .foregroundStyle(Color.telegramRed)
        .padding(.leading, 15)
        .background(alignment: .center) {
            Capsule().fill(Color.telegramRed.opacity(0.115)).frame(height: 40)
        }
        .task(id: canWarmExit) {
            guard canWarmExit else { return }
            // Warm the shader and the ordinary list once navigation has settled.
            // An earlier tap prepares them immediately in requestExit.
            try? await Task.sleep(for: .milliseconds(2400))
            guard !Task.isCancelled else { return }
            prepareExitWave(.warmUp)
        }
    }

    private func requestExit() {
        keyboard = false
        if !reduceMotion { prepareExitWave(.captureActiveChats) }
        withAnimation(reduceMotion ? nil : EmergencyMotion.confirmationFade) { confirmingExit = true }
    }

    private func cancelExit() {
        guard !finishingExit else { return }
        prepareExitWave(.discard)
        withAnimation(reduceMotion ? nil : EmergencyMotion.confirmationFade) { confirmingExit = false }
        exitButtonFocused = true
    }

    private func confirmExit(from source: CGRect) {
        guard model.emergencyMode, confirmingExit, !finishingExit else { return }
        finishingExit = true
        withAnimation(reduceMotion ? nil : EmergencyMotion.confirmedExit, completionCriteria: .logicallyComplete) {
            confirmingExit = false
        } completion: {
            finishExit(from: source)
        }
    }

    private func finishExit(from source: CGRect) {
        guard model.emergencyMode else {
            prepareExitWave(.discard)
            finishingExit = false
            return
        }
        let showingWave = !reduceMotion && beginExitWave(source)
        if !showingWave { prepareExitWave(.discard) }
        withTransaction(Transaction(animation: nil)) {
            model.endMode()
            finishingExit = false
        }
    }
    private func badge(_ value:String,color:Color,size:CGFloat = 19) -> some View {
        Text(value).font(.system(size:size*0.66,weight:.semibold)).foregroundStyle(.white)
            .padding(.horizontal,4).frame(minWidth:size,minHeight:size).background(color,in:Capsule())
    }
    private func row(_ name:String) -> some View {
        let peer = Person(rawValue:name.lowercased())
        let last = peer.flatMap { model.dialogue(with:$0).last }
        let count = peer.map { p in model.dialogue(with:p).filter { $0.recipient == model.person && model.unread.contains($0.id) }.count } ?? 0
        let extra = Self.samples[name]
        let pinned = !showingEmergencyChats && Self.pinnedNames.contains(name)
        let archive = name == "Archived Chats"
        let incoming = last?.sender != model.person
        return Button {
            if let peer { model.open(peer) } else { panel = name }
        } label: {
            HStack(spacing:10) {
                if let peer { Avatar(person:peer,size:56) } else {
                    Image(systemName:extra?.symbol ?? "bookmark.fill").font(.system(size:25,weight:.medium))
                        .foregroundStyle(.white).frame(width:56,height:56)
                        .background(LinearGradient(colors:[Color(rgb:extra?.top ?? 0x82b1ff),Color(rgb:extra?.bottom ?? 0x2a9ef1)],startPoint:.top,endPoint:.bottom),in:Circle())
                }
                VStack(alignment:.leading,spacing:2) {
                    HStack(spacing:4) {
                        Text(name).font(.system(size:17,weight:.semibold)).lineLimit(1)
                        Spacer(minLength:2)
                        if !incoming { TimeMark(time:"",outgoing:true,read:!(last.map { model.unread.contains($0.id) } ?? false)) }
                        Text(last?.time ?? extra?.time ?? "").font(.system(size:13)).foregroundStyle(Color.telegramGrey)
                    }
                    HStack(alignment:.center,spacing:6) {
                        Text(last?.text ?? extra?.preview ?? "").font(.system(size:15))
                            .foregroundStyle(Color.telegramGrey).lineLimit(2).frame(maxWidth:.infinity,alignment:.leading)
                        if count > 0 || extra?.count != nil {
                            badge(count > 0 ? String(count) : (extra?.count ?? ""), color: archive ? Color(rgb:0xb6b6bb) : .telegramBlue)
                        } else if pinned {
                            Image(systemName:"pin.fill").font(.system(size:13)).rotationEffect(.degrees(42))
                                .foregroundStyle(Color(rgb:0xb6b6bb))
                        }
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.padding(.horizontal,16).frame(height:68).contentShape(Rectangle())
                .background(pinned || archive ? Color.telegramPanel : .white)
                .overlay(alignment:.bottom) { Rectangle().fill(Color(rgb:0xc8c7cc)).frame(height:1/displayScale).padding(.leading,82).padding(.trailing,16) }
        }.buttonStyle(.plain).accessibilityIdentifier("chat-"+(peer?.rawValue ?? name))
    }
    private var tabBar: some View {
        HStack(spacing:0) {
            ForEach([["Contacts","person.crop.circle.fill"],["Calls","phone.fill"],["Chats","bubble.left.and.bubble.right.fill"],["Settings","gearshape"]],id: \.first) { item in
                let selected = item[0] == "Chats"
                Button {
                    if !selected { panel = item[0] }
                } label: {
                    // TabBarComponent.swift, ItemComponent (iOS stacked item): 54 pt tall, icon centred 20 pt
                    // below the top, title 10 pt medium (semibold when selected) with 7 pt below it,
                    // badge hung 5 pt into the icon's right edge and 2 pt below the top of the item.
                    ZStack(alignment:.top) {
                        Image("Icon"+item[0]).renderingMode(.template).resizable().scaledToFit().frame(width:30,height:30)
                            .overlay(alignment:.topLeading) {
                                if selected && !showingEmergencyChats {
                                    tabBadge(model.person == .sasha ? "9" : "8")
                                        .fixedSize().offset(x:25,y:-3).accessibilityHidden(true)
                                }
                            }.padding(.top,5)
                        Text(item[0]).font(.system(size:10,weight:selected ? .semibold : .medium))
                            .frame(height:12).padding(.top,35)
                    }.frame(maxWidth:.infinity).frame(height:54)
                        .foregroundStyle(selected ? Color.telegramBlue : .black)
                        .background(selected ? Color.telegramGrey.opacity(0.13) : Color.clear,in:.capsule)
                }
            }
        }.buttonStyle(.plain).padding(.horizontal,4).frame(height:61)
            .glassEffect(.regular,in:.capsule)
    }
    /// TabBarBadgeView: 12 pt medium white label in system red, 2 pt above and below the label,
    /// 4 pt at the sides, never narrower than it is tall.
    private func tabBadge(_ value:String) -> some View {
        let scale = max(1, displayScale)
        let line = ceil(UIFont.systemFont(ofSize:12,weight:.medium).lineHeight * scale) / scale
        return Text(value).font(.system(size:12,weight:.medium)).foregroundStyle(.white)
            .padding(.horizontal,4).frame(minWidth:line + 4).frame(height:line + 4)
            .background(Color(uiColor:.systemRed),in:Capsule())
    }
    @ViewBuilder private func auxiliary(_ title:String) -> some View {
        NavigationStack {
            List {
                if ["Contacts","New Message","Edit Chats"].contains(title) {
                    ForEach(model.emergencyMode ? model.contacts.filter(model.activeRecipients.contains) : model.contacts) { contact in
                        Button { panel = nil; model.open(contact) } label: {
                            HStack { Avatar(person:contact,size:38); Text(contact.name) }
                        }.buttonStyle(.plain)
                    }
                } else if let item = Self.samples[title] { Text(item.preview) }
                else if title == "Settings" { Label(model.person.name,systemImage:"person.crop.circle") }
            }.navigationTitle(title).toolbar { ToolbarItem(placement:.confirmationAction) { Button("Done") { panel = nil } } }
        }.presentationDetents([.medium,.large])
    }
    private struct Sample {
        let preview,time,symbol:String
        let top,bottom:Int
        var count:String? = nil
    }
    private static let samples = [
        "Archived Chats":Sample(preview:"Studio, Weekend Walks, Design Notes",time:"",symbol:"archivebox.fill",top:0x82b1ff,bottom:0x2a9ef1,count:"4"),
        "Studio":Sample(preview:"Olivia: The previews are ready.",time:"12:48 PM",symbol:"person.2.fill",top:0xe0a2f3,bottom:0x665fff),
        "Design Notes":Sample(preview:"New ideas for Friday",time:"11:54 AM",symbol:"bookmark.fill",top:0x82b1ff,bottom:0x2a9ef1,count:"7"),
        "Weekend Walks":Sample(preview:"Sam: See you at the park",time:"11:16 AM",symbol:"map.fill",top:0xa0de7e,bottom:0x26b470),
        "Field Recordings":Sample(preview:"Audio message",time:"9:41 AM",symbol:"waveform",top:0xff9500,bottom:0xff516a),
        "Saved Messages":Sample(preview:"Photo",time:"Yesterday",symbol:"bookmark.fill",top:0x82b1ff,bottom:0x2a9ef1)
    ]
}
