import AppKit
import SceneKit

let maxDice = 10
let usage = """
    usage: dice [-v] [--faces A,B,C,D,E,F] [N]
      N        number of dice (1-\(maxDice), default 1)
      -v       print each face as well as the result
      --faces  up to six comma-separated labels for the faces; prints the labels
               of the dice joined from left to right instead of the sum
    """

struct Options {
    var count = 1
    var verbose = false
    var faces: [String]?
}

func usageError() -> Never {
    FileHandle.standardError.write(Data((usage + "\n").utf8))
    exit(2)
}

func parseArgs() -> Options {
    var opts = Options()
    var args = CommandLine.arguments.dropFirst()
    while let arg = args.popFirst() {
        switch arg {
        case "-v", "--verbose":
            opts.verbose = true
        case "-h", "--help":
            print(usage)
            exit(0)
        case "--faces":
            guard let value = args.popFirst() else { usageError() }
            let labels = value.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
            guard labels.count <= 6, labels.allSatisfy({ !$0.isEmpty }) else { usageError() }
            // Fill missing faces by repeating the labels. Which labels get an extra face is
            // random, so every label is equally likely over many runs.
            var faces = labels
            while faces.count < 6 {
                faces += labels.shuffled().prefix(6 - faces.count)
            }
            opts.faces = faces
        default:
            guard let n = Int(arg), (1...maxDice).contains(n) else { usageError() }
            opts.count = n
        }
    }
    return opts
}

func makeContext(size: Int) -> CGContext {
    let ctx = CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.97, green: 0.97, blue: 0.95, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
    return ctx
}

// Face texture with a text label, shrunk to fit the face.
func labelImage(_ label: String) -> CGImage {
    let size = 256
    let s = CGFloat(size)
    let ctx = makeContext(size: size)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)

    func attributed(_ fontSize: CGFloat) -> NSAttributedString {
        NSAttributedString(string: label, attributes: [
            .font: NSFont.boldSystemFont(ofSize: fontSize),
            .foregroundColor: NSColor(white: 0.08, alpha: 1),
        ])
    }
    var text = attributed(s * 0.6)
    let bounds = text.size()
    let scale = min(1, s * 0.8 / bounds.width, s * 0.8 / bounds.height)
    if scale < 1 {
        text = attributed(s * 0.6 * scale)
    }
    let fitted = text.size()
    text.draw(at: CGPoint(x: (s - fitted.width) / 2, y: (s - fitted.height) / 2))

    NSGraphicsContext.restoreGraphicsState()
    return ctx.makeImage()!
}

// Face texture with pips. The 1 face uses a larger red pip.
func faceImage(_ n: Int) -> CGImage {
    let size = 256
    let s = Double(size)
    let ctx = makeContext(size: size)

    let lo = 0.25, mid = 0.5, hi = 0.75
    let pips: [Int: [(Double, Double)]] = [
        1: [(mid, mid)],
        2: [(lo, hi), (hi, lo)],
        3: [(lo, hi), (mid, mid), (hi, lo)],
        4: [(lo, lo), (lo, hi), (hi, lo), (hi, hi)],
        5: [(lo, lo), (lo, hi), (hi, lo), (hi, hi), (mid, mid)],
        6: [(lo, lo), (lo, mid), (lo, hi), (hi, lo), (hi, mid), (hi, hi)],
    ]
    let r = n == 1 ? s * 0.14 : s * 0.085
    if n == 1 {
        ctx.setFillColor(CGColor(red: 0.85, green: 0.08, blue: 0.12, alpha: 1))
    } else {
        ctx.setFillColor(CGColor(red: 0.08, green: 0.08, blue: 0.08, alpha: 1))
    }
    for (x, y) in pips[n]! {
        ctx.fillEllipse(in: CGRect(x: x * s - r, y: y * s - r, width: r * 2, height: r * 2))
    }
    return ctx.makeImage()!
}

// SCNBox material order is front(+z), right(+x), back(-z), left(-x), top(+y), bottom(-y).
// Opposite faces sum to 7.
let faceValues = [1, 3, 6, 4, 2, 5]
let faceNormals = [
    SCNVector3(0, 0, 1), SCNVector3(1, 0, 0), SCNVector3(0, 0, -1),
    SCNVector3(-1, 0, 0), SCNVector3(0, 1, 0), SCNVector3(0, -1, 0),
]

func length(_ v: SCNVector3) -> CGFloat {
    (v.x * v.x + v.y * v.y + v.z * v.z).squareRoot()
}

final class Roller: NSObject, NSApplicationDelegate {
    let opts: Options
    let pointsPerUnit: CGFloat = 110
    let dieSize: CGFloat = 1
    let tickInterval = 0.05

    var window: NSWindow!
    var dice: [SCNNode] = []
    var stillTime: [Double] = []
    var lastPose: [(SCNVector3, SCNQuaternion)?] = []
    var start = Date()
    var timer: Timer?

    init(opts: Options) {
        self.opts = opts
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let frame = screen.frame

        window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.setFrame(frame, display: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let view = SCNView(frame: NSRect(origin: .zero, size: frame.size))
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.scene = makeScene(size: frame.size)
        view.rendersContinuously = true
        view.isPlaying = true
        window.contentView = view
        window.orderFrontRegardless()

        start = Date()
        timer = Timer.scheduledTimer(withTimeInterval: tickInterval, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    func makeScene(size: CGSize) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        scene.physicsWorld.gravity = SCNVector3(0, -40, 0)

        // World: floor is y=0, x spans the screen width, z spans the screen height (+z = down).
        let w = size.width / pointsPerUnit
        let d = size.height / pointsPerUnit

        addCamera(to: scene, depth: d)
        addLights(to: scene, width: w, depth: d)
        addBounds(to: scene, width: w, depth: d)
        addDice(to: scene, width: w, depth: d)
        return scene
    }

    func addCamera(to scene: SCNScene, depth d: CGFloat) {
        let fov: CGFloat = 30
        let camera = SCNCamera()
        camera.fieldOfView = fov
        camera.projectionDirection = .vertical
        let height = (d / 2) / tan(fov / 2 * .pi / 180)
        camera.zNear = 0.1
        camera.zFar = Double(height + 10)
        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, height, 0)
        cameraNode.eulerAngles = SCNVector3(-CGFloat.pi / 2, 0, 0)
        scene.rootNode.addChildNode(cameraNode)
    }

    func addLights(to scene: SCNScene, width w: CGFloat, depth d: CGFloat) {
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light!.type = .ambient
        ambient.light!.intensity = 450
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        let light = SCNLight()
        light.type = .directional
        light.intensity = 800
        light.castsShadow = true
        light.shadowMode = .deferred
        light.shadowColor = NSColor(white: 0, alpha: 0.4)
        light.shadowRadius = 4
        light.shadowSampleCount = 8
        light.automaticallyAdjustsShadowProjection = false
        light.orthographicScale = max(w, d) / 2 + 2
        light.zNear = 1
        light.zFar = 60
        sun.light = light
        sun.position = SCNVector3(0, 30, 0)
        sun.eulerAngles = SCNVector3(-CGFloat.pi / 2 + 0.35, 0.3, 0)
        scene.rootNode.addChildNode(sun)
    }

    // Floor and walls along the screen edges.
    func addBounds(to scene: SCNScene, width w: CGFloat, depth d: CGFloat) {
        // Invisible floor that only receives shadows.
        let plane = SCNPlane(width: w * 2, height: d * 2)
        plane.firstMaterial!.lightingModel = .shadowOnly
        let floorView = SCNNode(geometry: plane)
        floorView.eulerAngles = SCNVector3(-CGFloat.pi / 2, 0, 0)
        scene.rootNode.addChildNode(floorView)

        let floor = staticBox(width: w * 2, height: 1, length: d * 2)
        floor.position = SCNVector3(0, -0.5, 0)
        floor.physicsBody!.friction = 1.0
        floor.physicsBody!.restitution = 0.6
        scene.rootNode.addChildNode(floor)

        let wallH: CGFloat = 40
        let walls = [
            staticBox(width: 1, height: wallH, length: d + 2, at: SCNVector3(-w / 2 - 0.5, wallH / 2, 0)),
            staticBox(width: 1, height: wallH, length: d + 2, at: SCNVector3(w / 2 + 0.5, wallH / 2, 0)),
            staticBox(width: w + 2, height: wallH, length: 1, at: SCNVector3(0, wallH / 2, -d / 2 - 0.5)),
            staticBox(width: w + 2, height: wallH, length: 1, at: SCNVector3(0, wallH / 2, d / 2 + 0.5)),
        ]
        for wall in walls {
            wall.physicsBody!.restitution = 0.6
            scene.rootNode.addChildNode(wall)
        }
    }

    func addDice(to scene: SCNScene, width w: CGFloat, depth d: CGFloat) {
        let materials = faceValues.map { v -> SCNMaterial in
            let m = SCNMaterial()
            if let faces = opts.faces {
                m.diffuse.contents = labelImage(faces[v - 1])
            } else {
                m.diffuse.contents = faceImage(v)
            }
            m.lightingModel = .blinn
            m.specular.contents = NSColor(white: 0.6, alpha: 1)
            m.shininess = 0.4
            return m
        }

        // Throw all dice from the same side, toward the other side.
        let dir: CGFloat = Bool.random() ? 1 : -1
        let n = opts.count
        for i in 0..<n {
            let box = SCNBox(width: dieSize, height: dieSize, length: dieSize, chamferRadius: dieSize * 0.12)
            box.materials = materials
            let node = SCNNode(geometry: box)

            let x = -dir * (w / 2 - 1.2 - .random(in: 0...0.8))
            let z = -d / 4 + d / 2 * (CGFloat(i) + 0.5) / CGFloat(n) + .random(in: -0.3...0.3)
            node.position = SCNVector3(x, 2 + CGFloat(i % 3) * 1.3, z)
            node.eulerAngles = SCNVector3(
                CGFloat.random(in: 0...(2 * .pi)), CGFloat.random(in: 0...(2 * .pi)), CGFloat.random(in: 0...(2 * .pi)))

            let body = SCNPhysicsBody(type: .dynamic, shape: SCNPhysicsShape(geometry: box))
            body.mass = 1
            body.restitution = 0.5
            body.friction = 1.0
            body.rollingFriction = 0
            body.damping = 0.05
            body.angularDamping = 0.1
            body.velocity = SCNVector3(
                dir * .random(in: 10...15), .random(in: 6...10), .random(in: -3...3))
            body.angularVelocity = SCNVector4(
                .random(in: -1...1), .random(in: -1...1), .random(in: -1...1), .random(in: 10...20))
            node.physicsBody = body

            scene.rootNode.addChildNode(node)
            dice.append(node)
        }
        stillTime = Array(repeating: 0, count: n)
        lastPose = Array(repeating: nil, count: n)
    }

    func staticBox(width: CGFloat, height: CGFloat, length: CGFloat, at position: SCNVector3 = SCNVector3(0, 0, 0)) -> SCNNode {
        let node = SCNNode()
        node.position = position
        let shape = SCNPhysicsShape(geometry: SCNBox(width: width, height: height, length: length, chamferRadius: 0))
        node.physicsBody = SCNPhysicsBody(type: .static, shape: shape)
        return node
    }

    // Returns the value of the face pointing up and how straight up it points (1 = flat).
    func topFace(_ node: SCNNode) -> (value: Int, flatness: CGFloat) {
        var best = (value: 0, flatness: -2.0 as CGFloat)
        for (i, normal) in faceNormals.enumerated() {
            let up = node.presentation.convertVector(normal, to: nil).y
            if up > best.flatness {
                best = (faceValues[i], up)
            }
        }
        return best
    }

    func tick() {
        let elapsed = Date().timeIntervalSince(start)
        var allStill = true
        for (i, node) in dice.enumerated() {
            // The model node's physicsBody keeps its initial velocity, so measure
            // how far the rendered node moved and turned since the last tick.
            let pos = node.presentation.worldPosition
            let rot = node.presentation.worldOrientation
            let last = lastPose[i]
            lastPose[i] = (pos, rot)
            guard let last else { continue }
            let d = SCNVector3(pos.x - last.0.x, pos.y - last.0.y, pos.z - last.0.z)
            let speed = length(d) / tickInterval
            let dot = abs(rot.x * last.1.x + rot.y * last.1.y + rot.z * last.1.z + rot.w * last.1.w)
            let angular = 2 * acos(min(dot, 1)) / tickInterval
            if speed < 0.3 && angular < 0.5 {
                stillTime[i] += tickInterval
            } else {
                stillTime[i] = 0
            }
            if stillTime[i] < 0.2 {
                allStill = false
            }
        }

        let timedOut = elapsed > 12
        guard elapsed > 0.5 && allStill || timedOut else { return }

        // A die leaning on another one or on a wall has no clear top face; bump it.
        if !timedOut {
            var bumped = false
            for (i, node) in dice.enumerated() where topFace(node).flatness < 0.95 {
                node.physicsBody?.applyForce(SCNVector3(.random(in: -2...2), 8, .random(in: -2...2)), asImpulse: true)
                node.physicsBody?.applyTorque(SCNVector4(1, 0, 1, 3), asImpulse: true)
                stillTime[i] = 0
                bumped = true
            }
            if bumped { return }
        }

        timer?.invalidate()
        // Read the dice from left to right as they appear on screen.
        let values = dice
            .sorted { $0.presentation.worldPosition.x < $1.presentation.worldPosition.x }
            .map { topFace($0).value }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            self.finish(values)
        }
    }

    func finish(_ values: [Int]) {
        let labels = values.map { opts.faces?[$0 - 1] ?? String($0) }
        let result = opts.faces == nil ? String(values.reduce(0, +)) : labels.joined()
        if opts.verbose {
            print(labels.joined(separator: " ") + " = " + result)
        } else {
            print(result)
        }
        fflush(stdout)
        exit(0)
    }
}

let opts = parseArgs()
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let roller = Roller(opts: opts)
app.delegate = roller
app.run()
