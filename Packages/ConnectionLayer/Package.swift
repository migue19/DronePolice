// swift-tools-version:5.9
// Copia local de ConnectionLayer 0.0.3 (migue19/ConnectionLayer), que no tiene Package.swift.
// Si el repositorio original agrega soporte para SPM, se puede reemplazar por la dependencia remota.
import PackageDescription

let package = Package(
    name: "ConnectionLayer",
    platforms: [.iOS(.v16)],
    products: [.library(name: "ConnectionLayer", targets: ["ConnectionLayer"])],
    targets: [.target(name: "ConnectionLayer")]
)
