import Foundation
import WidgetCore

/// One bundled example design. The files are copied from `lang/examples/` by
/// `scripts/sync-app-examples.mjs` so the app and the web renderer show the same
/// widgets.
struct ExampleWidget: Identifiable, Equatable {
    /// The file name without the extension, for example `date-tile`.
    let id: String
    let name: String
    let designJSON: String
    let design: WidgetDesign
}

enum ExampleLibrary {
    /// Reads every decodable design in the bundled `Examples` folder. Undecodable
    /// files are skipped rather than crashing the debug screen.
    static func load(bundle: Bundle = .main) -> [ExampleWidget] {
        let urls = examplesURLs(in: bundle)
        let examples: [ExampleWidget] = urls.compactMap { url in
            guard let data = try? Data(contentsOf: url),
                  let design = try? JSONDecoder().decode(WidgetDesign.self, from: data),
                  let json = String(data: data, encoding: .utf8)
            else { return nil }
            return ExampleWidget(
                id: url.deletingPathExtension().lastPathComponent,
                name: design.name,
                designJSON: json,
                design: design
            )
        }
        return examples.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// One sample design by file name, for chat generation. Mount Tam is a
    /// bundled sample rather than an A2 example, so it is loaded here on its
    /// own and stays out of the debug example list above.
    static func design(kind: SampleWidgetGeneration.SampleKind, bundle: Bundle = .main) -> WidgetDesign? {
        if kind == .mountTam,
           let url = bundle.url(forResource: "mount-tam", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let design = try? JSONDecoder().decode(WidgetDesign.self, from: data) {
            return design
        }
        return load(bundle: bundle).first(where: { $0.id == kind.rawValue })?.design
    }

    private static func examplesURLs(in bundle: Bundle) -> [URL] {
        // A folder reference keeps the `Examples` directory in the bundle. A
        // flattened copy lands the files at the bundle root, so try both.
        let nested = bundle.urls(forResourcesWithExtension: "json", subdirectory: "Examples") ?? []
        if !nested.isEmpty { return nested }
        return bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? []
    }
}
