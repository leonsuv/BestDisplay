import Foundation
import CoreGraphics
import CoreImage
import ColorSync
import AppKit

// MARK: - Hardware 1024-Entry RGB Gamma / Transfer-Table Engine

public struct RGBTransferTables: Equatable {
    public var red: [CGGammaValue]
    public var green: [CGGammaValue]
    public var blue: [CGGammaValue]

    public var isIdentity: Bool {
        guard red.count == green.count && green.count == blue.count && !red.isEmpty else { return false }
        let n = Double(red.count - 1)
        for i in 0..<red.count {
            let expected = Float(Double(i) / n)
            if abs(red[i] - expected) > 0.002 || abs(green[i] - expected) > 0.002 || abs(blue[i] - expected) > 0.002 {
                return false
            }
        }
        return true
    }
}

public enum HardwareLUTEngine {
    /// Tanner-Helland Planckian locus RGB multipliers for temperature slider (-1.0 warm 2700K ... 0.0 neutral 6500K ... +1.0 cool 11000K)
    public static func kelvinMultipliers(temperatureNormalized: Double) -> (r: Double, g: Double, b: Double) {
        if abs(temperatureNormalized) < 0.001 { return (1.0, 1.0, 1.0) }
        let kelvin: Double
        if temperatureNormalized < 0 {
            // -1.0 -> 2700K, 0.0 -> 6500K
            kelvin = 6500.0 + temperatureNormalized * 3800.0
        } else {
            // 0.0 -> 6500K, +1.0 -> 11500K
            kelvin = 6500.0 + temperatureNormalized * 5000.0
        }
        let temp = kelvin / 100.0
        var r: Double
        var g: Double
        var b: Double

        if temp <= 66.0 {
            r = 255.0
            g = 99.4708025861 * log(max(1.0, temp)) - 161.1195681661
            if temp <= 19.0 {
                b = 0.0
            } else {
                b = 138.5177312231 * log(temp - 10.0) - 305.0447927307
            }
        } else {
            r = 329.698727446 * pow(temp - 60.0, -0.1332047592)
            g = 288.1221695283 * pow(temp - 60.0, -0.0755148492)
            b = 255.0
        }
        let clamp255: (Double) -> Double = { min(1.0, max(0.0, $0 / 255.0)) }
        return (clamp255(r), clamp255(g), clamp255(b))
    }

    /// Generates 1024-entry float32 RGB transfer tables combining software sub-zero dimming, gamma, contrast, per-channel gain/gamma, Kelvin temperature, quantization, and inversion.
    public static func computeTransferTables(
        softwareDimFactor: Double, // 0.0 ... 1.0 (1.0 = no software dimming)
        zeroFloorPercent: Double = 0.0,
        dimmingGammaPercent: Double = 0.0,
        adjustments: ImageAdjustmentValues,
        tableSize: Int = 1024
    ) -> RGBTransferTables {
        let count = max(16, tableSize)
        var rTab = [CGGammaValue](repeating: 0, count: count)
        var gTab = [CGGammaValue](repeating: 0, count: count)
        var bTab = [CGGammaValue](repeating: 0, count: count)

        let floorNorm = min(0.95, max(0.0, zeroFloorPercent / 100.0))
        let effectiveDim = floorNorm + (1.0 - floorNorm) * min(1.0, max(0.0, softwareDimFactor))

        if adjustments.isSuspended {
            for i in 0..<count {
                let x = Double(i) / Double(count - 1)
                let v = Float(min(1.0, max(0.0, x * effectiveDim)))
                rTab[i] = v; gTab[i] = v; bTab[i] = v
            }
            return RGBTransferTables(red: rTab, green: gTab, blue: bTab)
        }

        let kelvin = kelvinMultipliers(temperatureNormalized: adjustments.temperature)
        let masterGain = pow(2.0, adjustments.gain)
        let rGain = masterGain * pow(2.0, adjustments.gainRed) * kelvin.r * effectiveDim
        let gGain = masterGain * pow(2.0, adjustments.gainGreen) * kelvin.g * effectiveDim
        let bGain = masterGain * pow(2.0, adjustments.gainBlue) * kelvin.b * effectiveDim

        // Dimming gamma compensation slightly steepens midtones when dimmed deeply
        let dimGammaBoost = (1.0 - effectiveDim) * (dimmingGammaPercent / 100.0) * 0.45
        let masterGammaExp = pow(2.0, -adjustments.gamma) * (1.0 + dimGammaBoost)
        let rGammaExp = max(0.15, min(5.0, masterGammaExp * pow(2.0, -adjustments.gammaRed)))
        let gGammaExp = max(0.15, min(5.0, masterGammaExp * pow(2.0, -adjustments.gammaGreen)))
        let bGammaExp = max(0.15, min(5.0, masterGammaExp * pow(2.0, -adjustments.gammaBlue)))

        let contrastSlope = pow(2.5, adjustments.contrast)
        let quantLevels: Double? = adjustments.quantization > 0.01
            ? max(2.0, round(64.0 - adjustments.quantization * 62.0))
            : nil

        func transform(_ x: Double, gammaExp: Double, gain: Double) -> Float {
            var v = pow(max(0.0, x), gammaExp)
            // Contrast pivoted around 0.5
            v = (v - 0.5) * contrastSlope + 0.5
            v = min(1.0, max(0.0, v))
            if let q = quantLevels {
                v = round(v * (q - 1.0)) / (q - 1.0)
            }
            if adjustments.invertColors {
                v = 1.0 - v
            }
            v *= gain
            return Float(min(1.0, max(0.0, v)))
        }

        for i in 0..<count {
            let x = Double(i) / Double(count - 1)
            rTab[i] = transform(x, gammaExp: rGammaExp, gain: rGain)
            gTab[i] = transform(x, gammaExp: gGammaExp, gain: gGain)
            bTab[i] = transform(x, gammaExp: bGammaExp, gain: bGain)
        }
        return RGBTransferTables(red: rTab, green: gTab, blue: bTab)
    }

    public static func applyToDisplay(
        _ displayID: CGDirectDisplayID,
        tables: RGBTransferTables,
        resetAtNeutralForHDR: Bool
    ) {
        if resetAtNeutralForHDR && tables.isIdentity {
            // Note: CGDisplayRestoreColorSyncSettings resets all displays; only call when single display or all neutral
            var identity = [CGGammaValue](repeating: 0, count: 256)
            for i in 0..<256 { identity[i] = Float(i) / 255.0 }
            CGSetDisplayTransferByTable(displayID, 256, identity, identity, identity)
            return
        }
        let n = UInt32(tables.red.count)
        CGSetDisplayTransferByTable(displayID, n, tables.red, tables.green, tables.blue)
    }

    /// Detects whether an external app (e.g. f.lux) overwrote our applied LUT table.
    public static func detectColorTableAnomaly(displayID: CGDirectDisplayID, expected: RGBTransferTables) -> Bool {
        var r = [CGGammaValue](repeating: 0, count: 1024)
        var g = [CGGammaValue](repeating: 0, count: 1024)
        var b = [CGGammaValue](repeating: 0, count: 1024)
        var sampleCount: UInt32 = 0
        guard CGGetDisplayTransferByTable(displayID, 1024, &r, &g, &b, &sampleCount) == .success,
              sampleCount > 2 else {
            return false
        }
        let lastIdx = Int(sampleCount - 1)
        let expLast = expected.red.last ?? 1.0
        return abs(r[lastIdx] - expLast) > 0.08
    }
}

// MARK: - UTF-8 .cube 3D-LUT Parser & CoreImage ColorCube Builder

public struct Loaded3DLUTCube: Equatable {
    public let title: String
    public let dimension: Int // 2 ... 128
    public let cubeDataRGBAFloat32: Data
}

public enum Cube3DLUTError: LocalizedError, Equatable {
    case unsupported1DLUT
    case invalidDimension(Int)
    case mismatchedEntryCount(expected: Int, actual: Int)
    case invalidEncoding

    public var errorDescription: String? {
        switch self {
        case .unsupported1DLUT:
            return "Eindimensionale (LUT_1D_SIZE) und gemischte CUBE-Dateien werden nicht unterstützt. Bitte verwende eine 3D-LUT (LUT_3D_SIZE 2..128)."
        case .invalidDimension(let d):
            return "Ungültige LUT_3D_SIZE (\(d)). Unterstützt werden Werte zwischen 2 und 128."
        case .mismatchedEntryCount(let exp, let act):
            return "Unvollständige 3D-LUT-Daten: Erwartet \(exp) RGB-Zeilen, gefunden \(act)."
        case .invalidEncoding:
            return "Die CUBE-Datei ist keine gültige UTF-8-Textdatei."
        }
    }
}

public enum Cube3DLUTParser {
    public static func parse(utf8Text: String, fallbackTitle: String = "Custom 3D LUT") throws -> Loaded3DLUTCube {
        var title = fallbackTitle
        var size: Int?
        var floats: [Float] = []

        for rawLine in utf8Text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty || line.hasPrefix("#") { continue }

            if line.uppercased().hasPrefix("LUT_1D_SIZE") {
                throw Cube3DLUTError.unsupported1DLUT
            }
            if line.uppercased().hasPrefix("TITLE") {
                if let firstQuote = line.firstIndex(of: "\""),
                   let lastQuote = line.lastIndex(of: "\""),
                   firstQuote < lastQuote {
                    title = String(line[line.index(after: firstQuote)..<lastQuote])
                }
                continue
            }
            if line.uppercased().hasPrefix("LUT_3D_SIZE") {
                let parts = line.split(whereSeparator: \.isWhitespace)
                if parts.count >= 2, let n = Int(parts[1]) {
                    guard (2...128).contains(n) else {
                        throw Cube3DLUTError.invalidDimension(n)
                    }
                    size = n
                    floats.reserveCapacity(n * n * n * 4)
                }
                continue
            }
            if line.uppercased().hasPrefix("DOMAIN_MIN") || line.uppercased().hasPrefix("DOMAIN_MAX") {
                continue
            }

            let parts = line.split(whereSeparator: \.isWhitespace)
            if parts.count >= 3,
               let r = Float(parts[0]),
               let g = Float(parts[1]),
               let b = Float(parts[2]) {
                floats.append(r)
                floats.append(g)
                floats.append(b)
                floats.append(1.0)
            }
        }

        guard let dim = size else {
            throw Cube3DLUTError.invalidDimension(0)
        }
        let expectedTriplets = dim * dim * dim
        let actualTriplets = floats.count / 4
        guard actualTriplets == expectedTriplets else {
            throw Cube3DLUTError.mismatchedEntryCount(expected: expectedTriplets, actual: actualTriplets)
        }

        let data = floats.withUnsafeBufferPointer { Data(buffer: $0) }
        return Loaded3DLUTCube(title: title, dimension: dim, cubeDataRGBAFloat32: data)
    }

    public static func parse(fileURL: URL) throws -> Loaded3DLUTCube {
        guard let str = try? String(contentsOf: fileURL, encoding: .utf8) else {
            throw Cube3DLUTError.invalidEncoding
        }
        return try parse(utf8Text: str, fallbackTitle: fileURL.deletingPathExtension().lastPathComponent)
    }
}

// MARK: - Complete 35+ CoreImage Real-Time Shader Filter Pipeline (Desktop CABackdropLayer + Stream/PiP)

public enum ShaderFilterPipeline {
    /// Builds an ordered array of standalone `CIFilter` objects ready for direct `WindowServer` compositing on `CABackdropLayer.filters`.
    /// Works directly on the live macOS desktop with SIP enabled and zero Screen Recording permission!
    public static func buildBackdropCIFilters(
        values: ImageAdjustmentValues,
        loadedLUT: Loaded3DLUTCube? = nil,
        softwareDimFactor: Double = 1.0,
        applyLUTStageInBackdrop: Bool = false
    ) -> [CIFilter] {
        if values.isSuspended { return [] }
        var chain: [CIFilter] = []
        let eps = 0.001

        // Optional 1D LUT fallback stage when hardware CGSetDisplayTransferByTable is disabled by user
        if applyLUTStageInBackdrop {
            if softwareDimFactor < 0.998 || abs(values.gain) > eps,
               let expF = CIFilter(name: "CIExposureAdjust") {
                expF.setDefaults()
                let dimEV = log2(max(0.02, softwareDimFactor))
                expF.setValue(values.gain + dimEV, forKey: kCIInputEVKey)
                chain.append(expF)
            }
            if abs(values.gamma) > eps, let gamF = CIFilter(name: "CIGammaAdjust") {
                gamF.setDefaults()
                gamF.setValue(max(0.2, min(4.5, pow(2.0, -values.gamma))), forKey: "inputPower")
                chain.append(gamF)
            }
            if abs(values.temperature) > eps, let tempF = CIFilter(name: "CITemperatureAndTint") {
                tempF.setDefaults()
                let kelvin = values.temperature < 0
                    ? (6500.0 + values.temperature * 3800.0)
                    : (6500.0 + values.temperature * 5000.0)
                tempF.setValue(CIVector(x: 6500, y: 0), forKey: "inputNeutral")
                tempF.setValue(CIVector(x: CGFloat(kelvin), y: 0), forKey: "inputTargetNeutral")
                chain.append(tempF)
            }
            if values.quantization > 0.01, let postF = CIFilter(name: "CIColorPosterize") {
                postF.setDefaults()
                let levels = max(2.0, round(64.0 - values.quantization * 62.0))
                postF.setValue(levels, forKey: "inputLevels")
                chain.append(postF)
            }
            if values.invertColors, let invF = CIFilter(name: "CIColorInvert") {
                invF.setDefaults()
                chain.append(invF)
            }
        }

        // 1. 3D-LUT (.cube) live desktop grading via CIColorCubeWithColorSpace
        if let lut = loadedLUT,
           let cubeFilter = CIFilter(name: "CIColorCubeWithColorSpace") {
            cubeFilter.setDefaults()
            cubeFilter.setValue(lut.dimension, forKey: "inputCubeDimension")
            cubeFilter.setValue(lut.cubeDataRGBAFloat32, forKey: "inputCubeData")
            cubeFilter.setValue(CGColorSpace(name: CGColorSpace.sRGB), forKey: "inputColorSpace")
            chain.append(cubeFilter)
        }

        // 2. Highlights & Shadows
        if abs(values.highlights - 1.0) > eps || abs(values.shadows) > eps,
           let f = CIFilter(name: "CIHighlightShadowAdjust") {
            f.setDefaults()
            f.setValue(values.highlights, forKey: "inputHighlightAmount")
            f.setValue(values.shadows, forKey: "inputShadowAmount")
            chain.append(f)
        }

        // 3. Saturation & Contrast
        let needContrastInBackdrop = applyLUTStageInBackdrop && abs(values.contrast) > eps
        if abs(values.saturation) > eps || needContrastInBackdrop,
           let f = CIFilter(name: "CIColorControls") {
            f.setDefaults()
            f.setValue(max(0.0, 1.0 + values.saturation), forKey: kCIInputSaturationKey)
            f.setValue(needContrastInBackdrop ? pow(2.2, values.contrast) : 1.0, forKey: kCIInputContrastKey)
            f.setValue(0.0, forKey: kCIInputBrightnessKey)
            chain.append(f)
        }

        // 4. Vibrance, Hue & Sepia
        if abs(values.vibrance) > eps, let f = CIFilter(name: "CIVibrance") {
            f.setDefaults()
            f.setValue(values.vibrance, forKey: "inputAmount")
            chain.append(f)
        }
        if abs(values.hue) > eps, let f = CIFilter(name: "CIHueAdjust") {
            f.setDefaults()
            f.setValue(values.hue * .pi, forKey: kCIInputAngleKey)
            chain.append(f)
        }
        if values.sepia > eps, let f = CIFilter(name: "CISepiaTone") {
            f.setDefaults()
            f.setValue(values.sepia, forKey: kCIInputIntensityKey)
            chain.append(f)
        }

        // 5. 2D Spatial Stylize & Halftone Shaders
        if values.vignette > eps, let f = CIFilter(name: "CIVignette") {
            f.setDefaults()
            f.setValue(values.vignette * 2.0, forKey: kCIInputIntensityKey)
            f.setValue(1.2, forKey: kCIInputRadiusKey)
            chain.append(f)
        }
        if values.pixellate > eps, let f = CIFilter(name: "CIPixellate") {
            f.setDefaults()
            f.setValue(1.0 + values.pixellate * 48.0, forKey: kCIInputScaleKey)
            chain.append(f)
        }
        if values.crystallize > eps, let f = CIFilter(name: "CICrystallize") {
            f.setDefaults()
            f.setValue(1.0 + values.crystallize * 45.0, forKey: kCIInputRadiusKey)
            chain.append(f)
        }
        if values.hexPixellate > eps, let f = CIFilter(name: "CIHexagonalPixellate") {
            f.setDefaults()
            f.setValue(1.0 + values.hexPixellate * 42.0, forKey: kCIInputScaleKey)
            chain.append(f)
        }
        if values.pointillize > eps, let f = CIFilter(name: "CIPointillize") {
            f.setDefaults()
            f.setValue(1.0 + values.pointillize * 36.0, forKey: kCIInputRadiusKey)
            chain.append(f)
        }
        if values.edges > eps, let f = CIFilter(name: "CIEdges") {
            f.setDefaults()
            f.setValue(values.edges * 8.0, forKey: kCIInputIntensityKey)
            chain.append(f)
        }
        if values.edgeWork > eps, let f = CIFilter(name: "CIEdgeWork") {
            f.setDefaults()
            f.setValue(0.5 + values.edgeWork * 6.0, forKey: kCIInputRadiusKey)
            chain.append(f)
        }
        if values.cmykHalftone > eps, let f = CIFilter(name: "CICMYKHalftone") {
            f.setDefaults()
            f.setValue(2.0 + values.cmykHalftone * 24.0, forKey: kCIInputWidthKey)
            chain.append(f)
        }
        if values.dotScreen > eps, let f = CIFilter(name: "CIDotScreen") {
            f.setDefaults()
            f.setValue(2.0 + values.dotScreen * 24.0, forKey: kCIInputWidthKey)
            chain.append(f)
        }
        if values.hatchedScreen > eps, let f = CIFilter(name: "CIHatchedScreen") {
            f.setDefaults()
            f.setValue(2.0 + values.hatchedScreen * 24.0, forKey: kCIInputWidthKey)
            chain.append(f)
        }
        if values.lineScreen > eps, let f = CIFilter(name: "CILineScreen") {
            f.setDefaults()
            f.setValue(2.0 + values.lineScreen * 20.0, forKey: kCIInputWidthKey)
            chain.append(f)
        }

        // 6. 2D Blur, Sharpen & Optical Shaders
        if values.noiseReduction > eps, let f = CIFilter(name: "CINoiseReduction") {
            f.setDefaults()
            f.setValue(values.noiseReduction * 0.1, forKey: "inputNoiseLevel")
            f.setValue(0.4, forKey: kCIInputSharpnessKey)
            chain.append(f)
        }
        if values.gaussianBlur > eps, let f = CIFilter(name: "CIGaussianBlur") {
            f.setDefaults()
            f.setValue(values.gaussianBlur * 25.0, forKey: kCIInputRadiusKey)
            chain.append(f)
        }
        if values.motionBlur > eps, let f = CIFilter(name: "CIMotionBlur") {
            f.setDefaults()
            f.setValue(values.motionBlur * 25.0, forKey: kCIInputRadiusKey)
            chain.append(f)
        }
        if values.unsharpMask > eps, let f = CIFilter(name: "CIUnsharpMask") {
            f.setDefaults()
            f.setValue(values.unsharpMask * 2.0, forKey: kCIInputIntensityKey)
            f.setValue(2.5, forKey: kCIInputRadiusKey)
            chain.append(f)
        }
        if values.sharpen > eps, let f = CIFilter(name: "CISharpenLuminance") {
            f.setDefaults()
            f.setValue(values.sharpen * 1.8, forKey: kCIInputSharpnessKey)
            chain.append(f)
        }
        if values.bloom > eps, let f = CIFilter(name: "CIBloom") {
            f.setDefaults()
            f.setValue(values.bloom * 1.5, forKey: kCIInputIntensityKey)
            f.setValue(10.0, forKey: kCIInputRadiusKey)
            chain.append(f)
        }
        if values.gloom > eps, let f = CIFilter(name: "CIGloom") {
            f.setDefaults()
            f.setValue(values.gloom * 1.5, forKey: kCIInputIntensityKey)
            f.setValue(10.0, forKey: kCIInputRadiusKey)
            chain.append(f)
        }

        // 7. Special Effect Shaders
        if values.monochrome, let f = CIFilter(name: "CIColorMonochrome") {
            f.setDefaults()
            f.setValue(CIColor(red: 0.75, green: 0.75, blue: 0.75), forKey: kCIInputColorKey)
            f.setValue(1.0, forKey: kCIInputIntensityKey)
            chain.append(f)
        }
        if values.thermalVision, let f = CIFilter(name: "CIFalseColor") {
            f.setDefaults()
            f.setValue(CIColor(red: 0.08, green: 0.0, blue: 0.45), forKey: "inputColor0")
            f.setValue(CIColor(red: 1.0, green: 0.88, blue: 0.12), forKey: "inputColor1")
            chain.append(f)
        }
        if values.xRay, let f = CIFilter(name: "CIXRay") {
            f.setDefaults()
            chain.append(f)
        }
        if values.medianFilter, let f = CIFilter(name: "CIMedianFilter") {
            f.setDefaults()
            chain.append(f)
        }
        if values.comicEffect, let f = CIFilter(name: "CIComicEffect") {
            f.setDefaults()
            chain.append(f)
        }

        return chain
    }

    public static func apply(
        to input: CIImage,
        values: ImageAdjustmentValues,
        loadedLUT: Loaded3DLUTCube? = nil
    ) -> CIImage {
        if values.isSuspended { return input }
        var img = input
        let extent = input.extent
        let eps = 0.001

        // 3D-LUT (.cube) first in grading chain
        if let lut = loadedLUT,
           let cubeFilter = CIFilter(name: "CIColorCubeWithColorSpace") {
            cubeFilter.setValue(img, forKey: kCIInputImageKey)
            cubeFilter.setValue(lut.dimension, forKey: "inputCubeDimension")
            cubeFilter.setValue(lut.cubeDataRGBAFloat32, forKey: "inputCubeData")
            cubeFilter.setValue(CGColorSpace(name: CGColorSpace.sRGB), forKey: "inputColorSpace")
            if let out = cubeFilter.outputImage { img = out }
        }

        // Highlights & Shadows
        if abs(values.highlights - 1.0) > eps || abs(values.shadows) > eps,
           let f = CIFilter(name: "CIHighlightShadowAdjust") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.highlights, forKey: "inputHighlightAmount")
            f.setValue(values.shadows, forKey: "inputShadowAmount")
            if let out = f.outputImage { img = out }
        }

        // Saturation & Contrast (if applied in stream/PiP shader pass)
        if abs(values.saturation) > eps,
           let f = CIFilter(name: "CIColorControls") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(max(0.0, 1.0 + values.saturation), forKey: kCIInputSaturationKey)
            f.setValue(1.0, forKey: kCIInputContrastKey)
            f.setValue(0.0, forKey: kCIInputBrightnessKey)
            if let out = f.outputImage { img = out }
        }

        // Vibrance
        if abs(values.vibrance) > eps,
           let f = CIFilter(name: "CIVibrance") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.vibrance, forKey: "inputAmount")
            if let out = f.outputImage { img = out }
        }

        // Hue
        if abs(values.hue) > eps,
           let f = CIFilter(name: "CIHueAdjust") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.hue * .pi, forKey: kCIInputAngleKey)
            if let out = f.outputImage { img = out }
        }

        // Sepia
        if values.sepia > eps,
           let f = CIFilter(name: "CISepiaTone") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.sepia, forKey: kCIInputIntensityKey)
            if let out = f.outputImage { img = out }
        }

        // Stylize & Halftone Filters
        if values.vignette > eps, let f = CIFilter(name: "CIVignette") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.vignette * 2.0, forKey: kCIInputIntensityKey)
            f.setValue(1.2, forKey: kCIInputRadiusKey)
            if let out = f.outputImage { img = out }
        }
        if values.pixellate > eps, let f = CIFilter(name: "CIPixellate") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(1.0 + values.pixellate * 48.0, forKey: kCIInputScaleKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.crystallize > eps, let f = CIFilter(name: "CICrystallize") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(1.0 + values.crystallize * 45.0, forKey: kCIInputRadiusKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.hexPixellate > eps, let f = CIFilter(name: "CIHexagonalPixellate") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(1.0 + values.hexPixellate * 42.0, forKey: kCIInputScaleKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.pointillize > eps, let f = CIFilter(name: "CIPointillize") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(1.0 + values.pointillize * 36.0, forKey: kCIInputRadiusKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.edges > eps, let f = CIFilter(name: "CIEdges") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.edges * 8.0, forKey: kCIInputIntensityKey)
            if let out = f.outputImage { img = out }
        }
        if values.edgeWork > eps, let f = CIFilter(name: "CIEdgeWork") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(0.5 + values.edgeWork * 6.0, forKey: kCIInputRadiusKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.cmykHalftone > eps, let f = CIFilter(name: "CICMYKHalftone") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(2.0 + values.cmykHalftone * 24.0, forKey: kCIInputWidthKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.dotScreen > eps, let f = CIFilter(name: "CIDotScreen") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(2.0 + values.dotScreen * 24.0, forKey: kCIInputWidthKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.hatchedScreen > eps, let f = CIFilter(name: "CIHatchedScreen") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(2.0 + values.hatchedScreen * 24.0, forKey: kCIInputWidthKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.lineScreen > eps, let f = CIFilter(name: "CILineScreen") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(2.0 + values.lineScreen * 20.0, forKey: kCIInputWidthKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }

        // Blur, Sharpen & Optics
        if values.noiseReduction > eps, let f = CIFilter(name: "CINoiseReduction") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.noiseReduction * 0.1, forKey: "inputNoiseLevel")
            f.setValue(0.4, forKey: kCIInputSharpnessKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.gaussianBlur > eps, let f = CIFilter(name: "CIGaussianBlur") {
            f.setValue(img.clampedToExtent(), forKey: kCIInputImageKey)
            f.setValue(values.gaussianBlur * 25.0, forKey: kCIInputRadiusKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.motionBlur > eps, let f = CIFilter(name: "CIMotionBlur") {
            f.setValue(img.clampedToExtent(), forKey: kCIInputImageKey)
            f.setValue(values.motionBlur * 25.0, forKey: kCIInputRadiusKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.unsharpMask > eps, let f = CIFilter(name: "CIUnsharpMask") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.unsharpMask * 2.0, forKey: kCIInputIntensityKey)
            f.setValue(2.5, forKey: kCIInputRadiusKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.sharpen > eps, let f = CIFilter(name: "CISharpenLuminance") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.sharpen * 1.8, forKey: kCIInputSharpnessKey)
            if let out = f.outputImage { img = out }
        }
        if values.bloom > eps, let f = CIFilter(name: "CIBloom") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.bloom * 1.5, forKey: kCIInputIntensityKey)
            f.setValue(10.0, forKey: kCIInputRadiusKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.gloom > eps, let f = CIFilter(name: "CIGloom") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(values.gloom * 1.5, forKey: kCIInputIntensityKey)
            f.setValue(10.0, forKey: kCIInputRadiusKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }

        // Special Toggles
        if values.monochrome, let f = CIFilter(name: "CIColorMonochrome") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(CIColor(red: 0.75, green: 0.75, blue: 0.75), forKey: kCIInputColorKey)
            f.setValue(1.0, forKey: kCIInputIntensityKey)
            if let out = f.outputImage { img = out }
        }
        if values.thermalVision, let f = CIFilter(name: "CIFalseColor") {
            f.setValue(img, forKey: kCIInputImageKey)
            f.setValue(CIColor(red: 0.08, green: 0.0, blue: 0.45), forKey: "inputColor0")
            f.setValue(CIColor(red: 1.0, green: 0.88, blue: 0.12), forKey: "inputColor1")
            if let out = f.outputImage { img = out }
        }
        if values.xRay, let f = CIFilter(name: "CIXRay") {
            f.setValue(img, forKey: kCIInputImageKey)
            if let out = f.outputImage { img = out }
        }
        if values.medianFilter, let f = CIFilter(name: "CIMedianFilter") {
            f.setValue(img, forKey: kCIInputImageKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }
        if values.comicEffect, let f = CIFilter(name: "CIComicEffect") {
            f.setValue(img, forKey: kCIInputImageKey)
            if let out = f.outputImage?.cropped(to: extent) { img = out }
        }

        return img
    }
}

// MARK: - ColorSync ICC Profile Manager

public struct ICCProfileItem: Identifiable, Hashable, Codable {
    public enum Category: String, Codable {
        case factory = "Farbprofil ab Werk"
        case system = "Systemprofile"
        case custom = "Retuschierte & eigene Farbprofile"
    }

    public var name: String
    public var urlPath: String
    public var category: Category
    public var id: String { urlPath }
}

public enum ColorProfileManager {
    public static func availableProfiles(for displayID: CGDirectDisplayID) -> [ICCProfileItem] {
        var results: [ICCProfileItem] = []
        var seenPaths = Set<String>()

        // 1. Factory profile from ColorSync device info
        if let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
           let rawInfo = ColorSyncDeviceCopyDeviceInfo(kColorSyncDisplayDeviceClass.takeUnretainedValue(), uuid)?.takeRetainedValue() as? [String: Any],
           let factoryDict = rawInfo["FactoryProfiles"] as? [String: Any] {
            for (_, val) in factoryDict {
                if let entry = val as? [String: Any],
                   let url = entry["DeviceProfileURL"] as? URL {
                    let desc = (entry["DeviceModeDescription"] as? String) ?? url.deletingPathExtension().lastPathComponent
                    if seenPaths.insert(url.path).inserted {
                        results.append(ICCProfileItem(name: desc, urlPath: url.path, category: .factory))
                    }
                }
            }
        }

        // 2. User / Retouched profiles in ~/Library/ColorSync/Profiles
        let userDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/ColorSync/Profiles")
        if let files = try? FileManager.default.contentsOfDirectory(at: userDir, includingPropertiesForKeys: nil) {
            for url in files where ["icc", "icm"].contains(url.pathExtension.lowercased()) {
                if seenPaths.insert(url.path).inserted {
                    results.append(ICCProfileItem(name: profileName(at: url), urlPath: url.path, category: .custom))
                }
            }
        }

        // 3. System RGB profiles in /System/Library/ColorSync/Profiles & /Library/ColorSync/Profiles
        let systemDirs = [
            URL(fileURLWithPath: "/System/Library/ColorSync/Profiles"),
            URL(fileURLWithPath: "/Library/ColorSync/Profiles")
        ]
        for dir in systemDirs {
            if let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                for url in files.sorted(by: { $0.lastPathComponent < $1.lastPathComponent })
                where ["icc", "icm"].contains(url.pathExtension.lowercased()) {
                    if seenPaths.insert(url.path).inserted {
                        results.append(ICCProfileItem(name: profileName(at: url), urlPath: url.path, category: .system))
                    }
                }
            }
        }
        return results
    }

    public static func activeProfileURL(for displayID: CGDirectDisplayID) -> URL? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
              let rawInfo = ColorSyncDeviceCopyDeviceInfo(kColorSyncDisplayDeviceClass.takeUnretainedValue(), uuid)?.takeRetainedValue() as? [String: Any] else {
            return nil
        }
        if let custom = rawInfo["CustomProfiles"] as? [String: Any],
           let url = custom["1"] as? URL {
            return url
        }
        if let factory = rawInfo["FactoryProfiles"] as? [String: Any],
           let defEntry = factory["1"] as? [String: Any],
           let url = defEntry["DeviceProfileURL"] as? URL {
            return url
        }
        return nil
    }

    public static func setActiveProfile(url: URL, for displayID: CGDirectDisplayID) -> Bool {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return false }
        let dict: [CFString: Any] = [
            kColorSyncDeviceDefaultProfileID.takeUnretainedValue(): url as CFURL,
            "1" as CFString: url as CFURL
        ]
        return ColorSyncDeviceSetCustomProfiles(
            kColorSyncDisplayDeviceClass.takeUnretainedValue(),
            uuid,
            dict as CFDictionary
        )
    }

    public static func resetToFactoryProfile(for displayID: CGDirectDisplayID) -> Bool {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return false }
        let dict: [CFString: Any] = [
            kColorSyncDeviceDefaultProfileID.takeUnretainedValue(): kCFNull!
        ]
        return ColorSyncDeviceSetCustomProfiles(
            kColorSyncDisplayDeviceClass.takeUnretainedValue(),
            uuid,
            dict as CFDictionary
        )
    }

    /// Creates a genuinely calibrated custom-gamma & custom-Kelvin-whitepoint ICC profile under ~/Library/ColorSync/Profiles!
    public static func createRetouchedProfile(
        named customName: String,
        gamma: Double,
        whitePointTemperatureKelvin: Double
    ) throws -> ICCProfileItem {
        let userDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/ColorSync/Profiles", isDirectory: true)
        try FileManager.default.createDirectory(at: userDir, withIntermediateDirectories: true)

        let kelvin = min(25000.0, max(2500.0, whitePointTemperatureKelvin))
        let clampedGamma = CGFloat(min(4.0, max(0.8, gamma)))

        // Kang et al. CIE 1931 (x, y) daylight/blackbody chromaticity approximation for 2500K..25000K
        let x: Double
        if kelvin <= 4000.0 {
            x = -0.2661239e9 / pow(kelvin, 3) - 0.2343589e6 / pow(kelvin, 2) + 0.8776956e3 / kelvin + 0.179910
        } else {
            x = -3.0258469e9 / pow(kelvin, 3) + 2.1070379e6 / pow(kelvin, 2) + 0.2226347e3 / kelvin + 0.240390
        }
        let y: Double
        if kelvin <= 2222.0 {
            y = -1.1063814 * pow(x, 3) - 1.34811020 * pow(x, 2) + 2.18555832 * x - 0.20219683
        } else if kelvin <= 4000.0 {
            y = -0.9549476 * pow(x, 3) - 1.37418593 * pow(x, 2) + 2.09137015 * x - 0.16748867
        } else {
            y =  3.0817580 * pow(x, 3) - 5.87338670 * pow(x, 2) + 3.75112997 * x - 0.37001483
        }

        let safeY = max(0.05, y)
        let whitePoint: [CGFloat] = [CGFloat(x / safeY), 1.0, CGFloat((1.0 - x - safeY) / safeY)]
        let blackPoint: [CGFloat] = [0.0, 0.0, 0.0]
        let gammaVec: [CGFloat] = [clampedGamma, clampedGamma, clampedGamma]
        // Display P3 primary matrix to CIE XYZ (D65-adapted primaries)
        let p3Matrix: [CGFloat] = [
            0.4865709, 0.2289746, 0.0000000,
            0.2656677, 0.6917385, 0.0451134,
            0.1982173, 0.0792869, 1.0439444
        ]

        let calibratedCS = CGColorSpace(
            calibratedRGBWhitePoint: whitePoint,
            blackPoint: blackPoint,
            gamma: gammaVec,
            matrix: p3Matrix
        ) ?? CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

        guard let baseData = calibratedCS.copyICCData() as Data? else {
            throw NSError(domain: "BestDisplay.ICC", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to synthesize calibrated ICC profile data."])
        }

        let safeFileName = customName
            .replacingOccurrences(of: "/", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let outURL = userDir.appendingPathComponent("\(safeFileName.isEmpty ? "BestDisplay-Calibrated" : safeFileName)-\(Int(kelvin))K-G\(String(format: "%.2f", gamma)).icc")
        try baseData.write(to: outURL, options: .atomic)
        return ICCProfileItem(name: outURL.deletingPathExtension().lastPathComponent, urlPath: outURL.path, category: .custom)
    }

    private static func profileName(at url: URL) -> String {
        if let prof = ColorSyncProfileCreateWithURL(url as CFURL, nil)?.takeRetainedValue(),
           let desc = ColorSyncProfileCopyDescriptionString(prof)?.takeRetainedValue() as String?,
           !desc.isEmpty {
            return desc
        }
        return url.deletingPathExtension().lastPathComponent
    }
}
