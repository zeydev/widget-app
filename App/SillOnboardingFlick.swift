import Foundation

/// The three Flick V11 paths in the original 393 pt coordinate space.
/// Each key holds time, center, scale, pitch, yaw, rotation and bank.
enum SillOnboardingFlick {
    static let hold = 0.7
    static let actions = 2.007
    static let restore = actions + 0.055
    static let end = 2.3333
    static let rolling = 1.9833

    // Carry the original column speed into the handoff, then coast to rest.
    static func drift(_ t: Double) -> Double {
        let duration = end - rolling
        let elapsed = min(duration, max(0, t - rolling))
        return elapsed * (1 - elapsed / (2 * duration))
    }

    static let flights = [
        Flight(image: 1, light: 1.3333, keys: [
            [0, 177, 306, 1.81, -51, -9, -28, -10],
            [0.315, 167.55, 276.4, 1.867, -42.84, -2.28, -34, -6],
            [0.625, 148, 256, 1.95, -39, -6, -28, -6],
            [1.018, 137, 239, 2.002, -35, 1, -23, -5],
            [1.3373, 138, 221, 2.087, -25, 2, -18, -5],
            [1.6633, 123, 214, 2.32, -11, 5, -5, -2.1],
            [1.877, 107, 210.5, 1.78, 0.65, 0, -0.66, -0.4],
            [1.9833, 106.2, 210, 1.724, 0, 0, 0, 0],
        ]),
        Flight(image: 10, light: 0.9267, keys: [
            [0, 196, 268, 1.85, -51, -9, -17, -10],
            [0.278, 199, 234, 1.975, -45, -7, -11, -6],
            [0.592, 215, 220, 2.004, -39, 2, -5, -1],
            [0.875, 234, 211, 2.131, -32, 3, 1.4, 2],
            [1.2537, 260, 222, 2.366, -14, -5, 5.6, 4],
            [1.503, 284, 241, 1.809, 1.5, -2, 1, 0.55],
            [1.6167, 286.8, 245.5, 1.724, 0, 0, 0, 0],
        ]),
        Flight(image: 11, light: 0.0400, keys: [
            [0, 215, 230, 1.89, -51, -9, -9, -10],
            [0.247, 225, 192, 2.008, -41, -3, -2.5, -2.8],
            [0.467, 209, 285, 2.794, -23, 5, -6, -7.5],
            [0.743, 215, 402, 3.475, -9, 4, -4, -3.4],
            [0.895, 249, 422, 3.065, -4, 1, -1, 0.6],
            [1.155, 285, 425.4, 1.785, 1, 0, 0.75, 0.55],
            [1.25, 286.8, 426.1, 1.724, 0, 0, 0, 0],
        ])
    ]

    static func ramp(_ t: Double, _ a: Double, _ b: Double) -> Double {
        let p = min(1, max(0, (t - a) / (b - a)))
        return p * p * (3 - 2 * p)
    }

    struct Flight {
        let image: Int
        let light: Double
        let keys: [[Double]]

        var goal: [Double] { keys[keys.count - 1] }
        var landing: Double { goal[0] }

        private func tangent(_ i: Int, _ c: Int) -> Double {
            guard i < keys.count - 1 else { return 0 }
            func slope(_ j: Int) -> Double {
                let a = keys[j], b = keys[j + 1]
                return (b[c] - a[c]) / (b[0] - a[0])
            }
            let next = slope(i)
            guard i > 0 else { return next * (c == 2 ? 0.88 : 0.57) }
            let prev = slope(i - 1)
            return prev * next > 0 ? 2 * prev * next / (prev + next) : 0
        }

        private func path(_ t: Double) -> [Double] {
            let i = keys.lastIndex { $0[0] <= t } ?? 0
            guard i < keys.count - 1 else { return goal }
            let a = keys[i], b = keys[i + 1], dt = b[0] - a[0]
            let u = max(0, (t - a[0]) / dt)
            let s = u * u * (3 - 2 * u)
            return a.indices.map { c -> Double in
                let slope = (1 - u) * tangent(i, c) - u * tangent(i + 1, c)
                return a[c] + (b[c] - a[c]) * s + dt * u * (1 - u) * slope
            }
        }

        func pose(_ t: Double, replay: Bool) -> [Double] {
            var p = entrancePose(t)
            if replay, image == 11 {
                // Keep the front pane and its shadow above the settled headline.
                // Lift only the downswing and rejoin the original spring before landing.
                let lift = SillOnboardingFlick.ramp(t, 0.247, 0.743)
                let release = SillOnboardingFlick.ramp(t, 0.80, 1.065)
                p[2] -= 80 * lift * (1 - release)
            }
            return p
        }

        // Carry the incoming velocity into the spring for the last 399 ms.
        private func entrancePose(_ t: Double) -> [Double] {
            guard t < landing else { return goal }
            let start = landing - 0.399
            guard t > start else { return path(t) }
            let a = path(start), prev = path(start - 0.00025), u = t - start
            return goal.indices.map { c -> Double in
                let z = 0.798 + (c == 1 || c == 2 ? 0.08 : c >= 4 ? -0.04 : 0)
                let frequency = 17.7 * (c >= 4 ? 1.09 : c == 3 ? 1.015 : 1)
                let b = z * frequency, w = sqrt(1 - z * z) * frequency
                let delta = a[c] - goal[c], velocity = (a[c] - prev[c]) / 0.00025
                let wave = delta * cos(w * u) + (velocity + b * delta) / w * sin(w * u)
                return goal[c] + exp(-b * u) * wave * (1 - SillOnboardingFlick.ramp(u, 0.324, 0.399))
            }
        }
    }
}
