import SwiftUI

struct MenuBarIconView: View {
    @ObservedObject var captureManager = CaptureManager.shared
    @State private var isAnimating = false
    
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: iconName)
                .symbolRenderingMode(.monochrome)
                .font(.system(size: 14, weight: .semibold))
                .rotationEffect(.degrees(isAnimating ? 360 : 0))
                .animation(
                    captureManager.processingTasksCount > 0 
                    ? Animation.linear(duration: 1).repeatForever(autoreverses: false) 
                    : .default,
                    value: isAnimating
                )
                .onAppear { isAnimating = captureManager.processingTasksCount > 0 }
                .onChange(of: captureManager.processingTasksCount) { newValue in
                    isAnimating = newValue > 0
                }
            
            if captureManager.processingTasksCount > 0 {
                Text("\(captureManager.processingTasksCount)")
                    .font(.system(size: 10, weight: .bold))
                    .monospacedDigit()
            }
        }
    }
    
    private var iconName: String {
        if captureManager.processingTasksCount > 0 {
            return "arrow.triangle.2.circlepath"
        } else {
            return "text.viewfinder"
        }
    }
}
