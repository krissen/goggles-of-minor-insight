import CoreImage
import CoreML
import Foundation
import os
import Vision

/// Text recognition and what the phone says about it. Apart from the capture so that the replay can stand in for it.
enum TextReading {
    static let everyKey = "timeEveryReading"
    static let cpuKey = "readOnCPU", priorityKey = "readAtUserPriority", bufferKey = "readPixelBuffer"

    struct Result {
        var found: [(box: CGRect, text: String)] = []
        var performMs = 0, cpuMs = 0
        var firstProgressMs: Int?
        var input = "CIImage", queue = ""
        var variations: [String] = []
        var error: NSError?
    }

    private static func request() -> VNRecognizeTextRequest {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        return request
    }

    /// `buffer` is the capture's own picture, where there still is one.
    static func perform(_ image: CIImage, buffer: CVPixelBuffer?) -> Result {
        var result = Result()
        let set = UserDefaults.standard
        let request = request()
        if set.bool(forKey: cpuKey) {
            result.variations.append("cpu")
            for (stage, devices) in (try? request.supportedComputeStageDevices) ?? [:] {
                if let cpu = devices.first(where: { if case .cpu = $0 { true } else { false } }) { request.setComputeDevice(cpu, for: stage) }
            }
        }
        var handler = VNImageRequestHandler(ciImage: image)
        if set.bool(forKey: bufferKey) {
            result.variations.append("pixel buffer")
            if let buffer { (handler, result.input) = (VNImageRequestHandler(cvPixelBuffer: buffer), "pixel buffer") }
        }
        // The thread's own class, not an override: a boost by override does not show in the class the line reports.
        let usual = qos_class_self()
        if set.bool(forKey: priorityKey) {
            result.variations.append("user priority")
            pthread_set_qos_class_self_np(QOS_CLASS_USER_INITIATED, 0)
        }
        result.queue = queueClass()
        let cpu = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
        let started = DispatchTime.now()
        // Vision tells no more of its work than this: before the first word of progress it may be loading a model.
        nonisolated(unsafe) var first: DispatchTime?
        request.progressHandler = { _, _, _ in first = first ?? DispatchTime.now() }
        do { try handler.perform([request]) } catch { result.error = error as NSError }
        result.performMs = Int((DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000)
        result.cpuMs = Int((clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - cpu) / 1_000_000)
        if set.bool(forKey: priorityKey), usual != QOS_CLASS_UNSPECIFIED { pthread_set_qos_class_self_np(usual, 0) }
        result.firstProgressMs = first.map { Int(($0.uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000) }
        result.found = (request.results ?? []).compactMap { result in
            result.topCandidates(1).first.map { (box: result.boundingBox, text: $0.string) }
        }
        return result
    }

    private static func queueClass() -> String {
        switch qos_class_self() {
        case QOS_CLASS_USER_INTERACTIVE: "user interactive"
        case QOS_CLASS_USER_INITIATED: "user initiated"
        case QOS_CLASS_UTILITY: "utility"
        case QOS_CLASS_BACKGROUND: "background"
        case QOS_CLASS_DEFAULT: "default"
        default: "unspecified"
        }
    }

    /// Megabytes the app may still take, and has taken.
    static func memory() -> (available: Int, used: Int) {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let got = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return (os_proc_available_memory() >> 20, got == KERN_SUCCESS ? Int(info.phys_footprint >> 20) : 0)
    }

    /// The settings the readings are made with, and the devices the system would run them on.
    static func setup() -> String {
        let request = request()
        let devices = (try? request.supportedComputeStageDevices).map { stages in
            stages.map { stage, devices in
                "\(stage.rawValue): " + devices.map { device in
                    switch device {
                    case .cpu: "cpu"
                    case .gpu: "gpu"
                    case .neuralEngine: "neural engine"
                    @unknown default: "another"
                    }
                }.joined(separator: " ")
            }.sorted().joined(separator: ", ")
        } ?? "not told"
        let languages = request.recognitionLanguages.joined(separator: " ")
        return "text recognition: accurate, revision \(request.revision), languages \(languages), language correction \(request.usesLanguageCorrection ? "on" : "off"), devices \(devices)"
    }

    /// Whether the system has compiled models of the app's in its cache: names and counts, no content.
    static func modelCache() -> String {
        let files = FileManager.default
        guard let caches = files.urls(for: .cachesDirectory, in: .userDomainMask).first, let inside = files.enumerator(at: caches, includingPropertiesForKeys: nil) else {
            return "model cache: not readable"
        }
        for case let url as URL in inside where url.lastPathComponent.contains("e5rt") {
            return "model cache: \(url.lastPathComponent), \((try? files.contentsOfDirectory(atPath: url.path).count) ?? 0) entries"
        }
        return "model cache: none"
    }
}
