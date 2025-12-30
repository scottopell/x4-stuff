//
//  ArticleToXTCApp.swift
//  ArticleToXTC
//
//  Created by Scott Opell on 12/29/25.
//

import SwiftUI

@main
struct ArticleToXTCApp: App {
    @StateObject private var device = X4Device()

    var body: some Scene {
        WindowGroup {
            MainView(device: device)
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

struct MainView: View {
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
