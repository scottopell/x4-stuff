//
//  ArticleToXTCApp.swift
//  ArticleToXTC
//

import SwiftUI

@main
struct ArticleToXTCApp: App {
    @StateObject private var device = X4Device()

    var body: some Scene {
        WindowGroup {
            #if os(macOS)
            MainViewMac(device: device)
            #else
            ContentViewiOS(device: device)
            #endif
        }
        #if os(macOS)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
        #endif
    }
}

#if os(macOS)
struct MainViewMac: View {
    @ObservedObject var device: X4Device
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            ContentView(device: device)
                .tabItem {
                    Label("Converter", systemImage: "doc.richtext")
                }
                .tag(0)

            NavigationStack {
                X4FileBrowser(device: device)
            }
            .tabItem {
                Label("Files", systemImage: "folder")
            }
            .tag(1)
        }
    }
}
#endif
