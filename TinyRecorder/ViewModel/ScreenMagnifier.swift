//
//  ScreenMagnifier.swift
//  TinyRecorder
//
//  Created by apple on 2024/4/25.
//
import SwiftUI

struct ScreenMagnifier: View {
    // Plain properties (not @State) so the hosting view's rootView can be updated in place.
    var screenShot: NSImage
    /// Offset (in points) applied when the capture rect is clipped by a display edge so the
    /// pixel under the pointer stays centered inside the magnifier window.
    var offset: CGSize = .zero
    
    var body: some View {
        ZStack {
            Rectangle()
                .fill(Color.clear)
                .overlay(
                    Rectangle()
                        .stroke(style: StrokeStyle(lineWidth: 2))
                        .padding(1)
                        .foregroundColor(.blue.opacity(0.5))
                )
                .background(
                    Image(nsImage: screenShot)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: screenShot.size.width * 3, height: screenShot.size.height * 3)
                        .offset(offset)
                )
                .clipped()
        }
    }
}
