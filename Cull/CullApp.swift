//
//  CullApp.swift
//  Cull
//
//  Created by Mary on 8/17/26.
//

import SwiftUI

@main
struct CullApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                // Cull is a dark-mode-only app.
                .preferredColorScheme(.dark)
        }
    }
}
