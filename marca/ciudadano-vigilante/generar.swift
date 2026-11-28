// Genera los maestros del logo de Ciudadano Vigilante (opción A, escudo con red).
// Uso: swift marca/ciudadano-vigilante/generar.swift <ruta a PublicSans[wght].ttf>
// Salida: SVG (texto convertido a curvas) y PNG en marca/ciudadano-vigilante/, y los PNG de la app
// en DronePolice/Assets.xcassets. Todo sale de la misma geometría del símbolo (cuadro de 100 × 100).

import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

// MARK: - Marca

struct RGB { let r, g, b: CGFloat; let hex: String }
func rgb(_ hex: String) -> RGB {
    let v = Int(hex.dropFirst(), radix: 16)!
    return RGB(r: CGFloat((v >> 16) & 255) / 255, g: CGFloat((v >> 8) & 255) / 255, b: CGFloat(v & 255) / 255, hex: hex)
}
let marino = rgb("#1C2B4A")
let blanco = rgb("#FFFFFF")
let noche = rgb("#0E1626")   // fondo del icono en modo oscuro

let fontURL = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "PublicSans.ttf")
guard CTFontManagerRegisterFontsForURL(fontURL as CFURL, .process, nil) else { fatalError("No se pudo cargar la fuente \(fontURL.path)") }

let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent()           // marca/ciudadano-vigilante
let repo = root.deletingLastPathComponent().deletingLastPathComponent()
let assets = repo.appendingPathComponent("DronePolice/Assets.xcassets")

// Símbolo: escudo (trazo 7) con tres vecinos unidos (trazo 5, nodos r 8.5).
let shield = "M50 7 L85 19 V47 C85 70 70 86 50 93 C30 86 15 70 15 47 V19 Z"
let nodes: [(CGFloat, CGFloat)] = [(50, 36), (36, 60), (64, 60)]

func shieldPath() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 50, y: 7)); p.addLine(to: CGPoint(x: 85, y: 19)); p.addLine(to: CGPoint(x: 85, y: 47))
    p.addCurve(to: CGPoint(x: 50, y: 93), control1: CGPoint(x: 85, y: 70), control2: CGPoint(x: 70, y: 86))
    p.addCurve(to: CGPoint(x: 15, y: 47), control1: CGPoint(x: 30, y: 86), control2: CGPoint(x: 15, y: 70))
    p.addLine(to: CGPoint(x: 15, y: 19)); p.closeSubpath()
    return p
}

/// Dibuja el símbolo en coordenadas 0–100 con el origen arriba a la izquierda.
func drawMark(_ ctx: CGContext, color: RGB) {
    ctx.setStrokeColor(red: color.r, green: color.g, blue: color.b, alpha: 1)
    ctx.setFillColor(red: color.r, green: color.g, blue: color.b, alpha: 1)
    ctx.setLineJoin(.round); ctx.setLineCap(.round)
    ctx.setLineWidth(7); ctx.addPath(shieldPath()); ctx.strokePath()
    ctx.setLineWidth(5)
    for (a, b) in [(0, 1), (0, 2), (1, 2)] {
        ctx.move(to: CGPoint(x: nodes[a].0, y: nodes[a].1)); ctx.addLine(to: CGPoint(x: nodes[b].0, y: nodes[b].1))
    }
    ctx.strokePath()
    for (x, y) in nodes { ctx.fillEllipse(in: CGRect(x: x - 8.5, y: y - 8.5, width: 17, height: 17)) }
}

func markSVG(color: RGB, dx: CGFloat = 0, dy: CGFloat = 0) -> String {
    let lines = [(0, 1), (0, 2), (1, 2)].map { a, b in
        "<line x1=\"\(nodes[a].0)\" y1=\"\(nodes[a].1)\" x2=\"\(nodes[b].0)\" y2=\"\(nodes[b].1)\"/>"
    }.joined()
    let circles = nodes.map { "<circle cx=\"\($0.0)\" cy=\"\($0.1)\" r=\"8.5\"/>" }.joined()
    return """
    <g transform="translate(\(fmt(dx)) \(fmt(dy)))" fill="\(color.hex)" stroke="\(color.hex)" stroke-linecap="round" stroke-linejoin="round">\
    <path d="\(shield)" fill="none" stroke-width="7"/>\
    <g stroke-width="5">\(lines)</g>\
    <g stroke="none">\(circles)</g></g>
    """
}

// MARK: - Texto a curvas

let baseDescriptor: CTFontDescriptor = {
    guard let descs = CTFontManagerCreateFontDescriptorsFromURL(fontURL as CFURL) as? [CTFontDescriptor], let d = descs.first else {
        fatalError("La fuente no tiene descriptores")
    }
    return d
}()

func font(weight: CGFloat, size: CGFloat) -> CTFont {
    let wght = 0x77676874 as CFNumber   // eje 'wght' de la fuente variable
    let desc = CTFontDescriptorCreateCopyWithVariation(baseDescriptor, wght, weight)
    let f = CTFontCreateWithFontDescriptor(desc, size, nil)
    let name = CTFontCopyPostScriptName(f) as String
    precondition(name.hasPrefix("PublicSans"), "Se cargó \(name) en lugar de Public Sans")
    return f
}

/// Contorno del texto con la línea base en y = 0 y el eje y hacia abajo. Devuelve el ancho de avance.
func textOutline(_ s: String, weight: CGFloat, size: CGFloat, tracking: CGFloat = 0) -> (CGPath, CGFloat) {
    let f = font(weight: weight, size: size)
    let attr = NSAttributedString(string: s, attributes: [kCTFontAttributeName as NSAttributedString.Key: f,
                                                         kCTKernAttributeName as NSAttributedString.Key: tracking])
    let line = CTLineCreateWithAttributedString(attr)
    let out = CGMutablePath()
    for run in CTLineGetGlyphRuns(line) as! [CTRun] {
        let n = CTRunGetGlyphCount(run)
        var glyphs = [CGGlyph](repeating: 0, count: n), pos = [CGPoint](repeating: .zero, count: n)
        CTRunGetGlyphs(run, CFRange(location: 0, length: n), &glyphs)
        CTRunGetPositions(run, CFRange(location: 0, length: n), &pos)
        for i in 0..<n {
            guard let g = CTFontCreatePathForGlyph(f, glyphs[i], nil) else { continue }
            out.addPath(g, transform: CGAffineTransform(translationX: pos[i].x, y: 0).scaledBy(x: 1, y: -1))
        }
    }
    return (out, CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil)))
}

func fmt(_ v: CGFloat) -> String { String(format: "%.2f", Double(v)).replacingOccurrences(of: ".00", with: "") }

func svgD(_ path: CGPath) -> String {
    var d = ""
    path.applyWithBlock { el in
        let p = el.pointee.points
        switch el.pointee.type {
        case .moveToPoint: d += "M\(fmt(p[0].x)) \(fmt(p[0].y))"
        case .addLineToPoint: d += "L\(fmt(p[0].x)) \(fmt(p[0].y))"
        case .addQuadCurveToPoint: d += "Q\(fmt(p[0].x)) \(fmt(p[0].y)) \(fmt(p[1].x)) \(fmt(p[1].y))"
        case .addCurveToPoint: d += "C\(fmt(p[0].x)) \(fmt(p[0].y)) \(fmt(p[1].x)) \(fmt(p[1].y)) \(fmt(p[2].x)) \(fmt(p[2].y))"
        case .closeSubpath: d += "Z"
        @unknown default: break
        }
    }
    return d
}

// MARK: - Composiciones

struct Layout { let width, height: CGFloat; let markOrigin: CGPoint; let markScale: CGFloat; let text: [(CGPath, CGPoint)] }

let size: CGFloat = 40
let (ciudadano, wC) = textOutline("Ciudadano", weight: 800, size: size, tracking: -0.4)
let (vigilante, wV) = textOutline("Vigilante", weight: 500, size: size, tracking: -0.4)

// Horizontal: símbolo de 100 a la izquierda, dos líneas a la derecha (líneas base en 44 y 88).
let horizontal = Layout(width: 118 + max(wC, wV) + 2, height: 100, markOrigin: .zero, markScale: 1,
                        text: [(ciudadano, CGPoint(x: 118, y: 46)), (vigilante, CGPoint(x: 118, y: 90))])
// Vertical: símbolo arriba y centrado, nombre en dos líneas debajo.
let vWidth = max(wC, wV, 100) + 4
let vertical = Layout(width: vWidth, height: 100 + 14 + 40 + 44 + 12, markOrigin: CGPoint(x: (vWidth - 100) / 2, y: 0), markScale: 1,
                      text: [(ciudadano, CGPoint(x: (vWidth - wC) / 2, y: 100 + 14 + 30)),
                             (vigilante, CGPoint(x: (vWidth - wV) / 2, y: 100 + 14 + 30 + 44))])

func layoutSVG(_ l: Layout, color: RGB, title: String) -> String {
    let texts = l.text.map { p, o in "<path transform=\"translate(\(fmt(o.x)) \(fmt(o.y)))\" d=\"\(svgD(p))\"/>" }.joined()
    return """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 \(fmt(l.width)) \(fmt(l.height))" role="img" aria-label="\(title)">
    <title>\(title)</title>
    \(markSVG(color: color, dx: l.markOrigin.x, dy: l.markOrigin.y))
    <g fill="\(color.hex)">\(texts)</g>
    </svg>

    """
}

func markOnlySVG(color: RGB) -> String {
    "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 100 100\" role=\"img\" aria-label=\"Ciudadano Vigilante\">\n<title>Ciudadano Vigilante</title>\n\(markSVG(color: color))\n</svg>\n"
}

// MARK: - PNG

func png(width: Int, height: Int, to url: URL, opaque: RGB? = nil, draw: (CGContext) -> Void) {
    let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: (opaque == nil ? CGImageAlphaInfo.premultipliedLast : CGImageAlphaInfo.noneSkipLast).rawValue)!
    if let bg = opaque { ctx.setFillColor(red: bg.r, green: bg.g, blue: bg.b, alpha: 1); ctx.fill(CGRect(x: 0, y: 0, width: width, height: height)) }
    ctx.translateBy(x: 0, y: CGFloat(height)); ctx.scaleBy(x: 1, y: -1)   // origen arriba a la izquierda
    draw(ctx)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("No se pudo escribir \(url.path)") }
}

func drawLayout(_ ctx: CGContext, _ l: Layout, color: RGB, scale: CGFloat) {
    ctx.saveGState(); ctx.scaleBy(x: scale, y: scale)
    ctx.saveGState(); ctx.translateBy(x: l.markOrigin.x, y: l.markOrigin.y); drawMark(ctx, color: color); ctx.restoreGState()
    ctx.setFillColor(red: color.r, green: color.g, blue: color.b, alpha: 1)
    for (p, o) in l.text { ctx.saveGState(); ctx.translateBy(x: o.x, y: o.y); ctx.addPath(p); ctx.fillPath(); ctx.restoreGState() }
    ctx.restoreGState()
}

func layoutPNG(_ l: Layout, color: RGB, width: Int, to url: URL) {
    let s = CGFloat(width) / l.width
    png(width: width, height: Int((l.height * s).rounded(.up)), to: url) { drawLayout($0, l, color: color, scale: s) }
}

/// Icono cuadrado: el símbolo ocupa el 62 % del lado, centrado.
func iconPNG(side: Int, bg: RGB?, mark: RGB, to url: URL) {
    png(width: side, height: side, to: url, opaque: bg) { ctx in
        let s = CGFloat(side) * 0.62 / 100
        ctx.translateBy(x: (CGFloat(side) - 100 * s) / 2, y: (CGFloat(side) - 100 * s) / 2)
        ctx.scaleBy(x: s, y: s)
        drawMark(ctx, color: mark)
    }
}

// MARK: - Salida

func write(_ s: String, _ name: String) { try! s.write(to: root.appendingPathComponent(name), atomically: true, encoding: .utf8) }

write(markOnlySVG(color: marino), "simbolo.svg")
write(markOnlySVG(color: blanco), "simbolo-blanco.svg")
write(layoutSVG(horizontal, color: marino, title: "Ciudadano Vigilante"), "logo-horizontal.svg")
write(layoutSVG(horizontal, color: blanco, title: "Ciudadano Vigilante"), "logo-horizontal-blanco.svg")
write(layoutSVG(vertical, color: marino, title: "Ciudadano Vigilante"), "logo-vertical.svg")
write(layoutSVG(vertical, color: blanco, title: "Ciudadano Vigilante"), "logo-vertical-blanco.svg")

iconPNG(side: 1024, bg: marino, mark: blanco, to: root.appendingPathComponent("icono-1024.png"))
layoutPNG(horizontal, color: marino, width: 1200, to: root.appendingPathComponent("logo-horizontal.png"))
layoutPNG(horizontal, color: blanco, width: 1200, to: root.appendingPathComponent("logo-horizontal-blanco.png"))

// Icono de la app (iOS 17+: un solo 1024 con variantes oscura y tintada).
let iconSet = assets.appendingPathComponent("AppIcon.appiconset")
iconPNG(side: 1024, bg: marino, mark: blanco, to: iconSet.appendingPathComponent("AppIcon-1024.png"))
iconPNG(side: 1024, bg: noche, mark: blanco, to: iconSet.appendingPathComponent("AppIcon-1024-oscuro.png"))
iconPNG(side: 1024, bg: rgb("#000000"), mark: blanco, to: iconSet.appendingPathComponent("AppIcon-1024-tintado.png"))

// Logo del login (blanco sobre el degradado marino) y logo de la pantalla de arranque.
// El arranque usa nombres propios (splash_*): iOS guarda en caché la imagen por nombre.
for (scale, suffix) in [(1, ""), (2, "@2x"), (3, "@3x")] {
    layoutPNG(horizontal, color: blanco, width: 300 * scale,
              to: assets.appendingPathComponent("Login/img_main_logo.imageset/logo-cv-blanco\(suffix).png"))
    layoutPNG(vertical, color: blanco, width: 210 * scale,
              to: assets.appendingPathComponent("splash_logo.imageset/splash-logo\(suffix).png"))
}

// Fondo del arranque: el mismo degradado del login (marino hasta el 60 %, luego a acero).
// Es una franja vertical; la pantalla de arranque la estira a todo lo ancho.
let acero = rgb("#4F6D96")
png(width: 8, height: 1400, to: assets.appendingPathComponent("splash_fondo.imageset/splash-fondo.png"), opaque: marino) { ctx in
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let colors = [CGColor(colorSpace: space, components: [marino.r, marino.g, marino.b, 1])!,
                  CGColor(colorSpace: space, components: [acero.r, acero.g, acero.b, 1])!] as CFArray
    let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0.6, 1.0])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 1400), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
print("Listo: horizontal \(fmt(horizontal.width))×\(fmt(horizontal.height)), vertical \(fmt(vertical.width))×\(fmt(vertical.height))")
