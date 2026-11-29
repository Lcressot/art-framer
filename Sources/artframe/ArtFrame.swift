import ArgumentParser
import Foundation
import FramerCore

@main
struct ArtFrame: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "artframe",
        abstract: L10n.tr("Frames images in batch from a JSON preset.",
                          "Encadre des images par lot à partir d'un préréglage JSON."),
        discussion: L10n.tr("""
        Output files get the given suffix ("\(L10n.defaultSuffix)" by default); the source \
        image is never replaced. In a folder, files that already end with this suffix \
        (or "_framed" / "_encadre") are skipped.
        Messages are in English or French depending on the system language; \
        ARTFRAMER_LANG=en or ARTFRAMER_LANG=fr forces the language.

        Examples:
          artframe -p galerie-blanche photo.jpg
          artframe -p style.json -o framed --format png -q 95 folder/
          artframe --list-presets
          artframe --print-preset bois-clair > my-style.json
        """, """
        Les fichiers produits reçoivent le suffixe donné (« \(L10n.defaultSuffix) » par défaut) ; \
        l'image source n'est jamais remplacée. Dans un dossier, les fichiers portant déjà ce \
        suffixe (ou « _framed » / « _encadre ») sont ignorés.
        Les messages sont en anglais ou en français selon la langue du système ; \
        ARTFRAMER_LANG=en ou ARTFRAMER_LANG=fr force la langue.

        Exemples :
          artframe -p galerie-blanche photo.jpg
          artframe -p style.json -o encadrees --format png -q 95 dossier/
          artframe --list-presets
          artframe --print-preset bois-clair > mon-style.json
        """),
        version: FramerCore.version
    )

    @Option(name: [.customShort("p"), .long], help: ArgumentHelp(stringLiteral: L10n.tr("JSON preset file, or name of a built-in preset (see --list-presets).", "Fichier de préréglage JSON, ou nom d'un préréglage fourni (voir --list-presets).")))
    var preset: String?

    @Option(name: [.short, .long], help: ArgumentHelp(stringLiteral: L10n.tr("Output folder (default: the folder of each image).", "Dossier de sortie (par défaut : celui de chaque image).")))
    var output: String?

    @Option(name: [.short, .long], help: ArgumentHelp(stringLiteral: L10n.tr("Output format: jpeg or png (default: the preset's).", "Format de sortie : jpeg ou png (par défaut : celui du préréglage).")))
    var format: String?

    @Option(name: [.short, .long], help: ArgumentHelp(stringLiteral: L10n.tr("JPEG quality from 0 to 100 (default: the preset's).", "Qualité JPEG de 0 à 100 (par défaut : celle du préréglage).")))
    var quality: Int?

    @Option(name: [.short, .long], help: ArgumentHelp(stringLiteral: L10n.tr("Suffix added to the name of the produced files.", "Suffixe ajouté au nom des fichiers produits.")))
    var suffix = L10n.defaultSuffix

    @Flag(help: ArgumentHelp(stringLiteral: L10n.tr("Replaces existing output files.", "Remplace les fichiers de sortie existants.")))
    var overwrite = false

    @Flag(name: [.short, .long], help: ArgumentHelp(stringLiteral: L10n.tr("Also scans subfolders.", "Parcourt aussi les sous-dossiers.")))
    var recursive = false

    @Option(name: [.short, .long], help: ArgumentHelp(stringLiteral: L10n.tr("Number of images processed in parallel (default: at most 4).", "Nombre d'images traitées en parallèle (par défaut : 4 au plus).")))
    var jobs: Int?

    @Flag(help: ArgumentHelp(stringLiteral: L10n.tr("Prints the default preset (JSON) and exits.", "Affiche le préréglage par défaut (JSON) et quitte.")))
    var printDefaultPreset = false

    @Option(help: ArgumentHelp(stringLiteral: L10n.tr("Prints a built-in preset (JSON) and exits.", "Affiche un préréglage fourni (JSON) et quitte.")))
    var printPreset: String?

    @Flag(help: ArgumentHelp(stringLiteral: L10n.tr("Lists the built-in presets and exits.", "Liste les préréglages fournis et quitte.")))
    var listPresets = false

    @Argument(help: ArgumentHelp(stringLiteral: L10n.tr("Images or folders to process.", "Images ou dossiers à traiter.")))
    var inputs: [String] = []

    func validate() throws {
        if printDefaultPreset || printPreset != nil || listPresets { return }
        guard preset != nil else { throw ValidationError(L10n.tr("The --preset option is required.", "L'option --preset est obligatoire.")) }
        guard !inputs.isEmpty else { throw ValidationError(L10n.tr("Give at least one image or folder.", "Indiquez au moins une image ou un dossier.")) }
        if let format, ExportSettings.Format(rawValue: format.lowercased()) == nil {
            throw ValidationError(L10n.tr("Unknown format \"\(format)\" (jpeg or png).", "Format inconnu « \(format) » (jpeg ou png)."))
        }
        if let quality, !(0...100).contains(quality) {
            throw ValidationError(L10n.tr("The quality must be between 0 and 100.", "La qualité doit être comprise entre 0 et 100."))
        }
        if let jobs, jobs < 1 { throw ValidationError(L10n.tr("--jobs must be at least 1.", "--jobs doit valoir au moins 1.")) }
    }

    mutating func run() async throws {
        if listPresets {
            for p in BuiltInPresets.all { print("\(p.id.padding(toLength: 22, withPad: " ", startingAt: 0)) \(p.name)") }
            return
        }
        if printDefaultPreset || printPreset != nil {
            let style: FrameStyle
            if let name = printPreset {
                guard let p = BuiltInPresets.named(name) else {
                    Console.error(L10n.tr("Unknown preset \"\(name)\" (see --list-presets).", "Préréglage inconnu « \(name) » (voir --list-presets)."))
                    throw ExitCode.failure
                }
                style = p.style
            } else {
                style = FrameStyle()
            }
            print(String(decoding: try style.encoded(), as: UTF8.self))
            return
        }

        var style = try Self.resolvePreset(preset!)
        if let format { style.export.format = ExportSettings.Format(rawValue: format.lowercased())! }
        if let quality { style.export.jpegQuality = quality }

        let outputDirectory = output.map { URL(fileURLWithPath: $0, isDirectory: true) }
        if let outputDirectory {
            try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
        }

        var plan = BatchPlan()
        plan.collect(inputs, recursive: recursive, suffix: suffix)
        plan.assignOutputs(directory: outputDirectory, suffix: suffix,
                           fileExtension: style.export.format.fileExtension, overwrite: overwrite)
        for message in plan.problems { Console.error(message) }
        for message in plan.skipped { Console.info(L10n.tr("skipped: \(message)", "ignoré : \(message)")) }

        guard !plan.jobs.isEmpty else {
            if plan.problems.isEmpty {
                Console.info(L10n.tr("Nothing to do.", "Rien à faire."))
                return
            }
            Console.error(L10n.tr("No image to process.", "Aucune image à traiter."))
            throw ExitCode.failure
        }

        let total = plan.jobs.count
        let concurrency = jobs ?? min(4, ProcessInfo.processInfo.activeProcessorCount)
        let clock = ContinuousClock()
        let start = clock.now
        var done = 0, failures = 0
        let frozenStyle = style

        await withTaskGroup(of: Outcome.self) { group in
            var pending = plan.jobs[...]
            func launchNext() {
                guard let job = pending.popFirst() else { return }
                group.addTask {
                    let t0 = ContinuousClock.now
                    do {
                        let r = try FramePipeline.process(input: job.input, output: job.output, style: frozenStyle)
                        return Outcome(job: job, result: .success(r), duration: ContinuousClock.now - t0)
                    } catch {
                        return Outcome(job: job, result: .failure(error), duration: ContinuousClock.now - t0)
                    }
                }
            }
            for _ in 0..<concurrency { launchNext() }
            for await outcome in group {
                done += 1
                let prefix = "[\(done)/\(total)]"
                switch outcome.result {
                case .success(let r):
                    Console.info("\(prefix) \(outcome.job.input.lastPathComponent) → \(r.output.lastPathComponent) "
                        + "(\(r.width)×\(r.height) px, \(Console.seconds(outcome.duration)))")
                case .failure(let error):
                    failures += 1
                    Console.error(L10n.tr("\(prefix) \(outcome.job.input.lastPathComponent): \(error.localizedDescription)", "\(prefix) \(outcome.job.input.lastPathComponent) : \(error.localizedDescription)"))
                }
                launchNext()
            }
        }

        let succeeded = total - failures
        var summary = L10n.tr("\(succeeded) image(s) framed", "\(succeeded) image(s) encadrée(s)")
        if !plan.skipped.isEmpty { summary += L10n.tr(", \(plan.skipped.count) skipped", ", \(plan.skipped.count) ignorée(s)") }
        let errors = failures + plan.problems.count
        if errors > 0 { summary += L10n.tr(", \(errors) error(s)", ", \(errors) erreur(s)") }
        Console.info(L10n.tr("\(summary) in \(Console.seconds(clock.now - start)).", "\(summary) en \(Console.seconds(clock.now - start))."))
        if errors > 0 { throw ExitCode.failure }
    }
}

extension ArtFrame {
    /// An existing file takes precedence; otherwise, the name of a built-in preset.
    static func resolvePreset(_ value: String) throws -> FrameStyle {
        let url = URL(fileURLWithPath: value)
        if FileManager.default.fileExists(atPath: url.path) {
            do {
                return try FrameStyle.load(from: url)
            } catch {
                Console.error(L10n.tr("Preset \"\(value)\": \(error.localizedDescription)", "Préréglage « \(value) » : \(error.localizedDescription)"))
                throw ExitCode.failure
            }
        }
        if let builtIn = BuiltInPresets.named(value) { return builtIn.style }
        let names = BuiltInPresets.all.map(\.id).joined(separator: ", ")
        Console.error(L10n.tr("Preset not found \"\(value)\": neither a file nor a built-in preset (\(names)).", "Préréglage introuvable « \(value) » : ni fichier, ni préréglage fourni (\(names))."))
        throw ExitCode.failure
    }
}

struct Job: Sendable {
    let input: URL
    let output: URL
}

struct Outcome: Sendable {
    let job: Job
    let result: Result<ProcessResult, any Error>
    let duration: Duration
}

/// List of files to process and their corresponding outputs.
struct BatchPlan {
    private(set) var inputFiles: [URL] = []
    private(set) var jobs: [Job] = []
    private(set) var skipped: [String] = []
    private(set) var problems: [String] = []

    mutating func collect(_ paths: [String], recursive: Bool, suffix: String) {
        let fm = FileManager.default
        var seen = Set<String>()
        // Files produced by an earlier run (any language) are not framed again.
        let alreadyFramedSuffixes = Set(L10n.knownSuffixes + [suffix]).filter { !$0.isEmpty }
        func add(_ url: URL) {
            let key = url.standardizedFileURL.resolvingSymlinksInPath().path
            if seen.insert(key).inserted { inputFiles.append(url) }
        }
        for path in paths {
            let url = URL(fileURLWithPath: path)
            var isDirectory: ObjCBool = false
            guard fm.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
                problems.append(L10n.tr("not found: \(path)", "introuvable : \(path)"))
                continue
            }
            guard isDirectory.boolValue else {
                add(url)
                continue
            }
            let found = Self.images(in: url, recursive: recursive)
                .filter { url in
                    let name = url.deletingPathExtension().lastPathComponent
                    return !alreadyFramedSuffixes.contains { name.hasSuffix($0) }
                }
            if found.isEmpty { skipped.append(L10n.tr("no image in \(path)", "aucune image dans \(path)")) }
            found.forEach(add)
        }
    }

    mutating func assignOutputs(directory: URL?, suffix: String, fileExtension: String, overwrite: Bool) {
        let fm = FileManager.default
        var claimed = Set<String>()
        for input in inputFiles {
            let name = input.deletingPathExtension().lastPathComponent + suffix + "." + fileExtension
            let output = (directory ?? input.deletingLastPathComponent()).appendingPathComponent(name)
            let key = output.standardizedFileURL.path
            if output.standardizedFileURL.resolvingSymlinksInPath() == input.standardizedFileURL.resolvingSymlinksInPath() {
                problems.append(L10n.tr("\(input.lastPathComponent): the output would replace the source image (add a suffix).", "\(input.lastPathComponent) : la sortie remplacerait l'image source (ajoutez un suffixe)."))
            } else if !claimed.insert(key).inserted {
                problems.append(L10n.tr("\(input.lastPathComponent): name conflict, \(name) is already produced by another image.", "\(input.lastPathComponent) : conflit de nom, \(name) est déjà produit par une autre image."))
            } else if !overwrite && fm.fileExists(atPath: output.path) {
                skipped.append(L10n.tr("\(name) already exists (use --overwrite)", "\(name) existe déjà (utilisez --overwrite)"))
            } else {
                jobs.append(Job(input: input, output: output))
            }
        }
    }

    private static func images(in directory: URL, recursive: Bool) -> [URL] {
        let fm = FileManager.default
        let keys: [URLResourceKey] = [.isRegularFileKey]
        let urls: [URL]
        if recursive {
            let e = fm.enumerator(at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])
            urls = (e?.allObjects as? [URL]) ?? []
        } else {
            urls = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        }
        return urls
            .filter { ImageLoader.supportedExtensions.contains($0.pathExtension.lowercased()) }
            .filter { (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }
}

enum Console {
    static func info(_ message: String) { print(message) }

    static func error(_ message: String) {
        FileHandle.standardError.write(Data((L10n.tr("error: ", "erreur : ") + message + "\n").utf8))
    }

    static func seconds(_ d: Duration) -> String {
        let s = Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18
        return L10n.number(s, fractionDigits: 2) + " s"
    }
}
