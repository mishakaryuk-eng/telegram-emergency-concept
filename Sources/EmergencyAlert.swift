import SwiftUI

struct EmergencyAlert: View {
    @ObservedObject var model: Conversation
    @State private var selection: [Person] = [.sasha]
    @State private var draft: [Person] = []
    @State private var editing = false
    @State private var remaining = 15
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private static let peoplePanelHeight: CGFloat = 384
    private var paused: Bool { editing || selection.isEmpty || scenePhase != .active }

    var body: some View {
        GeometryReader { geo in
            // Reserve room above for navigation, the title and address, and below
            // for the picker. On shorter screens, the alert content can scroll.
            let mapHeight = min(228, max(142, (geo.size.height - Self.peoplePanelHeight - 170).rounded(.down)))
            ZStack {
                Color.black.opacity(0.49).ignoresSafeArea()
                AlertEdgeGlow().ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
                VStack(alignment:.leading,spacing:0) {
                    Button { model.cancelAlert() } label: {
                        Text("Cancel").font(.system(size:16,weight:.semibold))
                            .foregroundStyle(.white).frame(width:79,height:41)
                    }.buttonStyle(TelegramGlassButtonStyle(shape: Capsule(), onDark: true))
                        .accessibilityIdentifier("emergency-cancel")
                    Spacer().frame(height: 12)
                    ScrollView {
                        VStack(alignment:.leading,spacing:0) {
                            Text("Emergency alert").font(.system(size:34,weight:.bold)).foregroundStyle(.white)
                                .accessibilityAddTraits(.isHeader)
                            VStack(spacing:0) {
                                LocationPreview(point: .demo, imageSize: LocationPreview.alertImageSize)
                                    .frame(height: mapHeight)
                                    .accessibilityIdentifier("emergency-map")
                                HStack(spacing:7) {
                                    Image(systemName:"location.fill").font(.system(size:13)).foregroundStyle(Color.telegramBlue)
                                    Text(SharedPoint.demoName).font(.system(size:15,weight:.medium))
                                }.padding(.horizontal,14).frame(maxWidth:.infinity,alignment:.leading).frame(height:42)
                            }.background(.white,in:.rect(cornerRadius:21)).clipShape(.rect(cornerRadius:21)).padding(.top,13)
                            HStack {
                                Text("Send to").font(.system(size:20,weight:.semibold)).foregroundStyle(.white)
                                Spacer()
                                Button { openPeople() } label: {
                                    HStack(spacing:4) {
                                        Image(systemName:"plus").font(.system(size:12,weight:.semibold))
                                        Text("Add People").font(.system(size:14,weight:.semibold))
                                    }.foregroundStyle(.white).padding(.horizontal,12).frame(height:32)
                                }.buttonStyle(TelegramGlassButtonStyle(shape: Capsule(), onDark: true))
                                    .anchorPreference(key: RecipientButtonAnchor.self, value: .bounds) { $0 }
                                    .opacity(editing ? 0 : 1)
                                    .padding(.vertical,6).contentShape(Rectangle())
                                    .accessibilityIdentifier("add-people")
                            }.padding(.top,19)
                            selectedPeople.frame(maxWidth: .infinity, alignment: .leading).opacity(editing ? 0 : 1)
                        }.frame(maxWidth:.infinity,alignment:.leading)
                            .background(ImmediateScrollTouches())
                    }.scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize)
                    VStack(spacing:12) {
                        if editing || selection.isEmpty {
                            Text(editing ? "Tap Done to restart the 15s timer." : "Timer paused")
                                .font(.system(size:14,weight:.medium))
                        } else {
                            HStack(spacing:7) {
                                Image(systemName:"clock").font(.system(size:15))
                                Text("Sending in \(remaining)s").font(.system(size:15,weight:.semibold)).monospacedDigit()
                                    .contentTransition(.numericText(countsDown: true))
                                    .animation(reduceMotion ? nil : EmergencyMotion.selection, value: remaining)
                            }
                        }
                        TelegramPrimaryButton(title: "Send Now") { model.sendAlert(to:Set(selection)) }
                            .disabled(editing || selection.isEmpty)
                    }.foregroundStyle(.white).frame(maxWidth:.infinity)
                        .padding(.top,10).padding(.bottom, min(43,max(8,geo.size.height-665)))
                        .opacity(editing ? 0 : 1)
                }.padding(.horizontal,24).padding(.top,4)
                    .allowsHitTesting(!editing).accessibilityHidden(editing)
            }
            .overlayPreferenceValue(RecipientButtonAnchor.self) { anchor in
                GeometryReader { space in
                    if let anchor {
                        let source = space[anchor]
                        let width = max(1, space.size.width - 48)
                        let height = min(Self.peoplePanelHeight, max(180,space.size.height - 16))
                        let top = max(8,min(source.minY, space.size.height - height - 5))
                        ZStack(alignment: .topLeading) {
                            if editing {
                                Color.black.opacity(0.055).ignoresSafeArea().contentShape(Rectangle())
                                    .onTapGesture { closePeople(save: false) }.accessibilityHidden(true).transition(.opacity)
                            }
                            RecipientMorphHost(
                                content: RecipientPicker(contacts: model.contacts, draft: $draft, active: editing,
                                                         cancel: { closePeople(save: false) }, done: { closePeople(save: true) }),
                                button: source.size, verticalCorrection: source.minY - top,
                                active: editing, reduceMotion: reduceMotion
                            )
                                .frame(width: width, height: height)
                                .accessibilityHidden(!editing)
                                .position(x: source.maxX - width/2, y: top + height/2)
                        }
                        .allowsHitTesting(editing)
                    }
                }
            }
        }
        .accessibilityAddTraits(.isModal)
        .task(id: paused) {
            guard !paused else { return }
            let clock = ContinuousClock()
            let deadline = clock.now.advanced(by:.seconds(remaining))
            while !Task.isCancelled {
                let delta = clock.now.duration(to:deadline).components
                let seconds = max(0,Int(ceil(Double(delta.seconds)+Double(delta.attoseconds)/1e18)))
                remaining = seconds
                if seconds == 0 { model.sendAlert(to:Set(selection)); return }
                do { try await Task.sleep(for:.milliseconds(100)) } catch { return }
            }
        }
    }
    @ViewBuilder private var selectedPeople: some View {
        if selection.isEmpty {
            Text("Choose at least one person.").font(.system(size:16)).foregroundStyle(.white)
                .padding(.top,4)
        } else {
            ScrollView(.horizontal) {
              HStack(spacing:15) {
                ForEach(selection) { person in
                    VStack(spacing:4) {
                        Avatar(person:person,size:45)
                        Text(person.name).font(.system(size:13,weight:.medium)).foregroundStyle(.white)
                    }.frame(width:57)
                }
              }
            }.scrollIndicators(.hidden).padding(.top,4)
        }
    }
    private func openPeople() {
        draft = selection
        withAnimation(reduceMotion ? nil : EmergencyMotion.recipients) { editing = true }
    }
    private func closePeople(save: Bool) {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(reduceMotion ? nil : EmergencyMotion.closeRecipients) {
            if save { selection = draft; remaining = 15 }
            editing = false
        }
    }
}
