import SwiftUI

struct GameView: View {
    @State private var game = SnakeGame()
    @State private var dragHandled = false
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    var body: some View {
        VStack(spacing: 16) {
            header
            board
                .aspectRatio(
                    CGFloat(SnakeGame.columns) / CGFloat(SnakeGame.rows),
                    contentMode: .fit
                )
                .padding(.horizontal)
            Text("スワイプで操作")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical)
        .background(Color(.systemBackground))
        .onAppear {
            game.onEat = { haptic.impactOccurred() }
            game.start()
        }
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("SCORE").font(.caption2).foregroundStyle(.secondary)
                Text("\(game.score)").font(.title.bold()).monospacedDigit()
            }
            Spacer()
            VStack(alignment: .trailing) {
                Text("BEST").font(.caption2).foregroundStyle(.secondary)
                Text("\(game.highScore)").font(.title.bold()).monospacedDigit()
            }
        }
        .padding(.horizontal, 24)
    }

    private var board: some View {
        Canvas { context, size in
            let cell = size.width / CGFloat(SnakeGame.columns)

            // 餌
            let foodRect = CGRect(
                x: CGFloat(game.food.x) * cell,
                y: CGFloat(game.food.y) * cell,
                width: cell, height: cell
            ).insetBy(dx: cell * 0.15, dy: cell * 0.15)
            context.fill(Path(ellipseIn: foodRect), with: .color(.red))

            // 蛇(頭は濃く)
            for (index, pos) in game.snake.enumerated() {
                let rect = CGRect(
                    x: CGFloat(pos.x) * cell,
                    y: CGFloat(pos.y) * cell,
                    width: cell, height: cell
                ).insetBy(dx: 1, dy: 1)
                let color: Color = index == 0 ? .green : .green.opacity(0.7)
                context.fill(
                    Path(roundedRect: rect, cornerRadius: cell * 0.25),
                    with: .color(color)
                )
            }
        }
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .gesture(
            DragGesture(minimumDistance: 15)
                .onChanged { value in
                    guard !dragHandled else { return }
                    dragHandled = true
                    let t = value.translation
                    if abs(t.width) > abs(t.height) {
                        game.turn(t.width > 0 ? .right : .left)
                    } else {
                        game.turn(t.height > 0 ? .down : .up)
                    }
                }
                .onEnded { _ in dragHandled = false }
        )
        .overlay {
            if game.isGameOver {
                gameOverOverlay
            }
        }
    }

    private var gameOverOverlay: some View {
        VStack(spacing: 16) {
            Text("GAME OVER")
                .font(.title.bold())
                .foregroundStyle(.white)
            Text("スコア: \(game.score)")
                .foregroundStyle(.white)
            Button {
                game.start()
            } label: {
                Text("もう一回")
                    .font(.headline)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(.green, in: Capsule())
                    .foregroundStyle(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

#Preview {
    GameView()
}
