//
//  Errors.swift
//
//
//  Created by Sam on 24/01/2024.
//

import Foundation
import DotLottiePlayer

/// Why the player refused a call, as reported by the rendering engine.
public enum DotLottieError: Int, Error, LocalizedError, CaseIterable {
    case unknown = 1
    case invalidParameter = 2
    case manifestNotAvailable = 3
    case animationNotLoaded = 4
    case insufficientCondition = 5
    case featureNotEnabled = 6
    case bufferTooSmall = 7
    /// The data is not a readable .lottie archive.
    case invalidArchive = 8
    /// The .lottie archive has no animation with the requested id.
    case animationNotFound = 9
    /// The animation data could not be parsed.
    case invalidAnimation = 10

    /// nil for `Success`; `.unknown` for a code this SDK version does not know.
    init?(_ result: dotlottieDotLottieResult) {
        if result == Success { return nil }
        self = DotLottieError(rawValue: Int(result.rawValue)) ?? .unknown
    }

    public var errorDescription: String? {
        switch self {
        case .unknown: return "The player reported an error."
        case .invalidParameter: return "An argument is not valid."
        case .manifestNotAvailable: return "No .lottie manifest is loaded."
        case .animationNotLoaded: return "No animation is loaded."
        case .insufficientCondition: return "The player is not ready for this call, for example no render target is set."
        case .featureNotEnabled: return "This build of the player does not include the feature."
        case .bufferTooSmall: return "The buffer is too small for the value."
        case .invalidArchive: return "The data is not a readable .lottie archive."
        case .animationNotFound: return "The .lottie archive has no animation with that id."
        case .invalidAnimation: return "The animation data could not be parsed."
        }
    }
}

enum PlayerErrors: Error {
    case setFrameError
    case resizeError
    case stopError
    case pauseError
    case playError
    case bufferAllocationError
    case rendererConfigurationError
    case invalidRenderSize
}

enum FileErrors : Error {
    case invalidFileExtension
    case fileNotFound(path: String)
    case widthHeightNotFound
    case framerateNotFound
}

enum FetchErrors: Error {
    case fileNotFound(animationName: String, extensionName: String)
    case couldNotExportFromBundle(animationName: String)
}

enum NetworkingErrors: Error {
    case invalidServerResponse
    case invalidURL
}
