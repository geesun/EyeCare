/*
 * Copyright (c) 2025, Qixiang Xu. All rights reserved.
 *
 * SPDX-License-Identifier: BSD-3-Clause
 */

import SwiftUI

struct RestView: View {
    @ObservedObject var manager: EyeCareManager
    let isLongRest: Bool
    let duration: Int
    let backgroundImage: NSImage?
    let showQuotes: Bool
    let onSkip: () -> Void
    
    private var quote: String = ""
    
    init(manager: EyeCareManager, isLongRest: Bool, duration: Int, backgroundImage: NSImage? = nil, showQuotes: Bool = true, onSkip: @escaping () -> Void) {
        self.manager = manager
        self.isLongRest = isLongRest
        self.duration = duration
        self.backgroundImage = backgroundImage
        self.showQuotes = showQuotes
        self.onSkip = onSkip
        self.quote = QuotesManager.shared.getCurrentRandomQuote() ?? "休息一下吧！"
        print("初始化的名言: \(self.quote)")
    }

    private var remainingTime: Int {
        manager.restRemainingSeconds
    }
    
    var body: some View {
        GeometryReader { proxy in
            ZStack {
            // 背景 - 使用自定义背景图片
            if let image = backgroundImage {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .edgesIgnoringSafeArea(.all)
                    .overlay(
                        Color.black.opacity(0.3) // 添加暗色遮罩以提高文字可读性
                    )
            } else {
                // 默认背景
                LinearGradient(
                    gradient: Gradient(colors: [.blue.opacity(0.8), .purple.opacity(0.8)]),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .edgesIgnoringSafeArea(.all)
            }
            
                VStack(spacing: 30) {
                // 名言 - 只有当设置启用时才显示
                if showQuotes && !quote.isEmpty {
                    Text(quote)
                        .font(.system(size: 32, weight: .medium))
                        .fontWeight(.medium)
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                        .shadow(radius: 2)
                }
                
                // 倒计时显示
                Text(formatTime(remainingTime))
                    .font(.system(size: 60, weight: .bold))
                    .foregroundColor(.white)
                    .shadow(radius: 5)
                
                // 进度条
                VStack(spacing: 8) {
                    // 正确的进度计算（已完成的进度）
                    // 调整进度条宽度为屏幕的一半
                    ProgressView(value: Double(duration - remainingTime), total: Double(duration))
                        .progressViewStyle(LinearProgressViewStyle(tint: .white))
                        .frame(height: 40)  // 保持适当的高度
                        .frame(maxWidth: 300)  // 设置最大宽度为 300pt（大约是屏幕宽度的一半）
                    
                    // 显示时间文本
                    Text("\(formatTime(remainingTime)) / \(formatTime(duration))")
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.8))
                }
                
                // 跳过按钮
                Button(action: {
                    onSkip()
                }) {
                    Text(LocalizedStrings.skipThisTime)
                        .font(.caption)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.1))
                        .foregroundColor(.white)
                        .cornerRadius(5)
                }
                .buttonStyle(PlainButtonStyle())
                }
                .padding()
                .position(x: proxy.size.width / 2, y: proxy.size.height / 2)
            }
            .ignoresSafeArea()
        }
    }
    
    private func formatTime(_ seconds: Int) -> String {
        let minutes = seconds / 60
        let seconds = seconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }
    
}
