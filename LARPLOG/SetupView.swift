import SwiftUI
import UniformTypeIdentifiers

struct SetupView: View {
    @EnvironmentObject var spoofer: Spoofer
    @State private var importing = false
    @State private var testing = false
    @State private var testResult: String?
    @State private var testOK = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Neon.black.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    NeonTitle(text: "SETUP")
                    Text("Do these once. After that you only need this iPhone, Wi-Fi and LocalDevVPN switched on.")
                        .font(.system(size: 14))
                        .foregroundStyle(Neon.muted)

                    step(1, "Pairing file", done: spoofer.isReady,
                         text: "Made once on any Windows PC or Mac with the iPhone plugged in. LARPLOG Desktop has a MAKE PAIRING FILE button. Then send the file to this iPhone (for example by email or iCloud Drive) and import it here.") {
                        Button(spoofer.isReady ? "Replace pairing file" : "Import pairing file") { importing = true }
                            .buttonStyle(.borderedProminent)
                    }

                    step(2, "Developer Mode", done: nil,
                         text: "Settings › Privacy & Security › Developer Mode › On, then restart. The switch shows up after LARPLOG is installed with SideStore.") { EmptyView() }

                    step(3, "LocalDevVPN", done: nil,
                         text: "Free app from the App Store. Open it and tap Connect. It doesn't send your traffic anywhere: it only lets LARPLOG talk to this iPhone's developer service.") {
                        Button("Get LocalDevVPN") {
                            if let u = URL(string: "https://apps.apple.com/app/id6755608044") { openURL(u) }
                        }
                        .buttonStyle(.bordered)
                    }

                    step(4, "Test", done: testResult == nil ? nil : testOK,
                         text: "Checks the whole chain. The first test downloads Apple's developer tools (about 20 MB).") {
                        Button(testing ? "Testing…" : "Test connection") {
                            testing = true
                            Task {
                                let err = await spoofer.testConnection()
                                testOK = err == nil
                                testResult = err ?? "All good. Open LOCATION LARP and pick a place."
                                testing = false
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(testing || !spoofer.isReady)
                    }
                    if let testResult {
                        Text(testResult)
                            .font(.system(size: 13))
                            .foregroundStyle(testOK ? Neon.chalk : Color(red: 1, green: 0.55, blue: 0.6))
                    }

                    Text("Good to know: the fake location ends when LocalDevVPN disconnects, Wi-Fi drops or you tap STOP. Snapchat and some other apps can lock accounts that use a simulated location.")
                        .font(.system(size: 12))
                        .foregroundStyle(Neon.muted)
                        .padding(.top, 8)
                }
                .padding(20)
            }
        }
        .navigationTitle("")
        .toolbarBackground(Neon.black, for: .navigationBar)
        .onAppear { spoofer.refreshSetup() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.propertyList, .xml, .data, .item]) { result in
            switch result {
            case .success(let url):
                do {
                    try SetupStore.savePairing(from: url)
                    testResult = nil
                } catch {
                    testOK = false
                    testResult = error.localizedDescription
                }
                spoofer.refreshSetup()
            case .failure(let error):
                testOK = false
                testResult = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private func step<Action: View>(_ n: Int, _ title: String, done: Bool?, text: String, @ViewBuilder action: () -> Action) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text("\(n)")
                    .font(.system(size: 13, weight: .heavy))
                    .foregroundStyle(Neon.black)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(done == true ? Neon.purple : Neon.chalk))
                Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(Neon.chalk)
                Spacer()
                if done == true { Image(systemName: "checkmark.circle.fill").foregroundStyle(Neon.purple) }
                if done == false { Image(systemName: "xmark.circle.fill").foregroundStyle(.red) }
            }
            Text(text).font(.system(size: 13)).foregroundStyle(Neon.muted)
            action()
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Neon.panel))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Neon.steel, lineWidth: 1))
    }
}
