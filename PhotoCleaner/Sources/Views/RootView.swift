import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var session: CleanerSession
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            switch session.phase {
            case .loading:
                ProgressView("正在读取本机相册…")
                    .tint(.white)
                    .foregroundStyle(.white)
            case .denied:
                PermissionDeniedView()
            case .finished:
                FinishView()
            case .swiping, .confirming, .reviewing:
                SwipeDeckView()
                    .allowsHitTesting(session.phase == .swiping)

                if session.phase == .confirming {
                    BatchConfirmView()
                        .transition(.opacity)
                }
                if session.phase == .reviewing {
                    BatchReviewView()
                        .transition(.opacity)
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: session.phase)
        .alert("出错了", isPresented: Binding(
            get: { session.errorMessage != nil },
            set: { if !$0 { session.errorMessage = nil } }
        )) {
            Button("好", role: .cancel) { session.errorMessage = nil }
        } message: {
            Text(session.errorMessage ?? "")
        }
        .onChange(of: scenePhase) { newPhase in
            // 从系统设置授权返回后自动重新读取
            if newPhase == .active, session.phase == .denied {
                Task { await session.load() }
            }
        }
    }
}

struct PermissionDeniedView: View {
    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 56))
                .foregroundStyle(.gray)
            Text("需要相册权限")
                .font(.title3.bold())
            Text("请在系统设置中允许本应用访问相册，并选择“完全访问”，否则无法删除照片。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("打开设置") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}

struct FinishView: View {
    @EnvironmentObject private var session: CleanerSession

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 64))
                .foregroundStyle(.green)
            Text("全部处理完成")
                .font(.title2.bold())
            Text("共删除 \(session.totalDeleted) 项\n已移入「最近删除」，30 天内可恢复")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button("重新读取相册") {
                Task { await session.load() }
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 6)
        }
        .padding()
    }
}
