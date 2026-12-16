import Foundation

@main struct PrepareAssets {
    static func main() async {
        guard CommandLine.arguments.count == 3 else { exit(2) }
        let assets = ModelAssets(directory: URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true))
        let resources = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
        let required = ["model.safetensors", "tokenizer.json", "alba.safetensors"]
        do {
            for name in required {
                guard let asset = ModelAssets.files.first(where: { $0.name == name }) else { exit(2) }
                let size = ByteCountFormatter.string(fromByteCount: asset.size, countStyle: .file)
                print("Checking \(name) (\(size))…")
                try await assets.prepare([asset]) { _ in }
                try FileManager.default.copyItem(at: assets.location(name), to: resources.appendingPathComponent(name))
            }
        } catch {
            FileHandle.standardError.write(Data("Model setup failed. \(error.localizedDescription)\nRun the installer again to retry.\n".utf8))
            exit(1)
        }
    }
}
