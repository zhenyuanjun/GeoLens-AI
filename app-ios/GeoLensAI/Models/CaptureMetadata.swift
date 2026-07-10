import Foundation
import UIKit

enum CaptureMode: String, CaseIterable, Identifiable, Codable, Equatable {
    case rock
    case microscope
    case macro

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rock:
            return "Rock"
        case .microscope:
            return "Microscope"
        case .macro:
            return "Macro"
        }
    }

    var samplePhotoType: String {
        rawValue
    }

    var defaultMagnification: String? {
        switch self {
        case .microscope:
            return "200x"
        case .rock, .macro:
            return nil
        }
    }
}

struct CaptureMetadata: Codable, Equatable {
    let captureMode: CaptureMode
    let timestamp: Date
    let deviceModel: String
    let magnification: String?
    let orientation: String

    init(
        captureMode: CaptureMode,
        timestamp: Date,
        deviceModel: String,
        magnification: String?,
        orientation: String
    ) {
        self.captureMode = captureMode
        self.timestamp = timestamp
        self.deviceModel = deviceModel
        self.magnification = magnification
        self.orientation = orientation
    }

    static func current(captureMode: CaptureMode, timestamp: Date = Date()) -> CaptureMetadata {
        CaptureMetadata(
            captureMode: captureMode,
            timestamp: timestamp,
            deviceModel: UIDevice.current.geolensModelIdentifier,
            magnification: captureMode.defaultMagnification,
            orientation: UIDevice.current.geolensOrientationName
        )
    }
}

private extension UIDevice {
    var geolensModelIdentifier: String {
        var systemInfo = utsname()
        uname(&systemInfo)

        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { result, element in
            guard let value = element.value as? Int8, value != 0 else {
                return
            }

            result.append(Character(UnicodeScalar(UInt8(value))))
        }

        return identifier.isEmpty ? model : identifier
    }

    var geolensOrientationName: String {
        switch orientation {
        case .portrait:
            return "portrait"
        case .portraitUpsideDown:
            return "portraitUpsideDown"
        case .landscapeLeft:
            return "landscapeLeft"
        case .landscapeRight:
            return "landscapeRight"
        case .faceUp:
            return "faceUp"
        case .faceDown:
            return "faceDown"
        case .unknown:
            return "portrait"
        @unknown default:
            return "portrait"
        }
    }
}
