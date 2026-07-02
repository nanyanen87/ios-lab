import Foundation
import Observation

struct GridPos: Hashable {
    var x: Int
    var y: Int
}

enum Direction {
    case up, down, left, right

    var delta: (dx: Int, dy: Int) {
        switch self {
        case .up: (0, -1)
        case .down: (0, 1)
        case .left: (-1, 0)
        case .right: (1, 0)
        }
    }

    var opposite: Direction {
        switch self {
        case .up: .down
        case .down: .up
        case .left: .right
        case .right: .left
        }
    }
}

@MainActor
@Observable
final class SnakeGame {
    static let columns = 15
    static let rows = 22

    private(set) var snake: [GridPos] = []
    private(set) var food = GridPos(x: 0, y: 0)
    private(set) var score = 0
    private(set) var highScore = UserDefaults.standard.integer(forKey: "highScore")
    private(set) var isGameOver = false

    private var direction: Direction = .up
    private var pendingDirection: Direction = .up
    private var tickTask: Task<Void, Never>?
    var onEat: (() -> Void)?

    // スコアが上がるほど速くなる(下限 80ms)
    private var tickInterval: Duration {
        .milliseconds(max(80, 220 - score * 5))
    }

    func start() {
        tickTask?.cancel()
        let cx = Self.columns / 2
        let cy = Self.rows / 2
        snake = [GridPos(x: cx, y: cy), GridPos(x: cx, y: cy + 1), GridPos(x: cx, y: cy + 2)]
        direction = .up
        pendingDirection = .up
        score = 0
        isGameOver = false
        placeFood()

        tickTask = Task { [weak self] in
            while let self, !Task.isCancelled, !self.isGameOver {
                try? await Task.sleep(for: self.tickInterval)
                self.tick()
            }
        }
    }

    func turn(_ newDirection: Direction) {
        guard newDirection != direction.opposite else { return }
        pendingDirection = newDirection
    }

    private func tick() {
        guard !isGameOver else { return }
        direction = pendingDirection

        let head = snake[0]
        let next = GridPos(x: head.x + direction.delta.dx, y: head.y + direction.delta.dy)

        let hitWall = next.x < 0 || next.x >= Self.columns || next.y < 0 || next.y >= Self.rows
        // 尻尾は今フレームで抜けるので衝突対象から除く
        let hitSelf = snake.dropLast().contains(next)
        if hitWall || hitSelf {
            isGameOver = true
            tickTask?.cancel()
            if score > highScore {
                highScore = score
                UserDefaults.standard.set(highScore, forKey: "highScore")
            }
            return
        }

        snake.insert(next, at: 0)
        if next == food {
            score += 1
            onEat?()
            placeFood()
        } else {
            snake.removeLast()
        }
    }

    private func placeFood() {
        let occupied = Set(snake)
        var candidates: [GridPos] = []
        for x in 0..<Self.columns {
            for y in 0..<Self.rows {
                let pos = GridPos(x: x, y: y)
                if !occupied.contains(pos) {
                    candidates.append(pos)
                }
            }
        }
        food = candidates.randomElement() ?? GridPos(x: 0, y: 0)
    }
}
