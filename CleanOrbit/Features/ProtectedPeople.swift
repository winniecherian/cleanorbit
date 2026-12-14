import Foundation
import Vision
import CoreGraphics

/// "Protect People": faces the person chose. Photos showing them are never suggested for removal.
/// Face prints stay on the device and are never uploaded.
struct ProtectedPerson: Identifiable, Codable, Hashable {
    var id = UUID()
    var name: String
    var prints: [Data]          // archived VNFeaturePrintObservation of face crops
    var thumbnail: Data?        // small JPEG of the first face, for the list
}

@MainActor
final class ProtectedPeopleStore: ObservableObject {
    @Published private(set) var people: [ProtectedPerson] = []

    private let url: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("protected-people-v1.json")
    }()

    init() {
        if let data = try? Data(contentsOf: url),
           let list = try? JSONDecoder().decode([ProtectedPerson].self, from: data) {
            people = list
        }
    }

    func add(_ person: ProtectedPerson) { people.append(person); save() }

    func remove(_ person: ProtectedPerson) { people.removeAll { $0.id == person.id }; save() }

    func rename(_ person: ProtectedPerson, to name: String) {
        guard let i = people.firstIndex(where: { $0.id == person.id }) else { return }
        people[i].name = name; save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(people) { try? data.write(to: url, options: .atomic) }
    }

    /// A thread-safe snapshot the scanner can use off the main actor.
    func matcher() -> FaceMatcher { FaceMatcher(people: people) }
}

/// Compares faces in a photo with the protected people.
struct FaceMatcher: @unchecked Sendable {
    /// Feature-print distance below which two face crops count as the same person.
    static let threshold: Float = 0.62
    private let prints: [VNFeaturePrintObservation]

    init(people: [ProtectedPerson]) {
        prints = people.flatMap(\.prints).compactMap { FaceMatcher.unarchive($0) }
    }

    var isEmpty: Bool { prints.isEmpty }

    func showsProtectedPerson(in image: CGImage) -> Bool {
        guard !prints.isEmpty else { return false }
        for box in ImageMetrics.faces(image) {
            guard let crop = ImageMetrics.crop(image, face: box), let fp = ImageMetrics.featurePrint(crop) else { continue }
            for p in prints {
                if let d = ImageMetrics.distance(fp, p), d < FaceMatcher.threshold { return true }
            }
        }
        return false
    }

    /// Makes face prints from photos the person picked. Uses the largest face in each photo.
    static func facePrints(from images: [CGImage]) -> (prints: [Data], thumbnail: CGImage?) {
        var out: [Data] = []
        var thumb: CGImage?
        for image in images {
            let boxes = ImageMetrics.faces(image).sorted { $0.width * $0.height > $1.width * $1.height }
            guard let box = boxes.first, let crop = ImageMetrics.crop(image, face: box),
                  let fp = ImageMetrics.featurePrint(crop), let data = archive(fp) else { continue }
            out.append(data)
            if thumb == nil { thumb = crop }
        }
        return (out, thumb)
    }

    static func archive(_ fp: VNFeaturePrintObservation) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: fp, requiringSecureCoding: true)
    }

    static func unarchive(_ data: Data) -> VNFeaturePrintObservation? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: data)
    }
}
