//
//  WaterfallRenderer.swift
//  Waterfall
//
//  Created by Douglas Adams on 10/7/17.
//  Copyright © 2017 Douglas Adams. All rights reserved.
//

// Receives waterfall lines from the radio and renders their history with Metal.

import Foundation
import MetalKit
import xLib6000

public final class WaterfallRenderer: NSObject, MTKViewDelegate {
    
    // Each new row advances through the circular history. The newest row draws at the top.
    // swiftlint:disable colon
    // MARK: - Public properties
    
//    var updateNeeded                          = true                          // true == recalc texture coords
    
    struct Intensity {
        var i                                   : UInt16 = 0
    }
    
    struct BinData {
        var firstBinFrequency                   : Float = 0.0
        var binBandwidth                        : Float = 0.0
    }
    
    struct Constants {
        var blackLevel                          : UInt16 = 0
        var colorGain                           : UInt16 = 0
        var numberOfBufferLines                 : UInt16 = 0
        var numberOfScreenLines                 : UInt16 = 0
        var topLineIndex                        : UInt16 = 0
        var binsPerLine                         : UInt16 = 0
        var startingFrequency                   : Float = 0.0
        var endingFrequency                     : Float = 0.0
    }
    
    // MARK: - Private properties
    
    private var _params                       : Params!
    
    // values chosen to accomodate the largest possible waterfall
    static let rowsPerTick = 50
    static let historyCapacity = 2048                       // must be >= max number of lines
    private let kMaxIntensities               = 3360                       // must be >= max number of Bins
    
    private var _metalView                    : MTKView!
    private var _commandQueue                 : MTLCommandQueue!
//    private var _binData                      = BinData()
    private var _device                       : MTLDevice!
    
    private var _intensityBuffer              : MTLBuffer!
    private var _pipelineState                : MTLRenderPipelineState!
    private var _gradientSamplerState         : MTLSamplerState!
    private var _gradientTexture              : MTLTexture!
    private var _binDataBuffer                : MTLBuffer!
    
    private var _writeIndex                   = 0
    // Store row lengths in units of 1/rowsPerTick second to avoid rounding drift.
    private var secondsPerTick = 5
    private var rowDuration: TimeInterval { Double(secondsPerTick) / Double(Self.rowsPerTick) }
    private var rowLengths = [Int](repeating: 0, count: WaterfallRenderer.historyCapacity)
    private var displayOffsets = [UInt16](repeating: 0, count: WaterfallRenderer.historyCapacity)
    private var offsetsDirty = true
    private var rowStart: TimeInterval?
    private var previousBinCount = 0
    
    private let _waterQ                       = DispatchQueue(label: AppDelegate.kAppName + ".waterQ", attributes: [.concurrent])
    private var _waterDrawQ                   = DispatchQueue(label: AppDelegate.kAppName + ".waterDrawQ")
    private var _isDrawing                    : DispatchSemaphore = DispatchSemaphore(value: 1)
    
    private let kGradientSize                 = 256
    
    private var _constants                    : Constants {
        get { _waterQ.sync { __constants } }
        set { _waterQ.sync(flags: .barrier) { __constants = newValue } } }
    
    // *** Backing properties (Do NOT use) ***
    
    private var __constants                   = Constants()
//    private var __topLine                     = 0
    
    // swiftlint:enable colon
    // MARK: - Initialization
    
    init(view: MTKView, params: Params, clearColor color: NSColor) {
        
        _metalView = view
        _params = params
        _metalView.preferredFramesPerSecond = 30
        
        super.init()

        // set the Metal view Clear color
        clearColor(color)
    }
    
    // MARK: - Private methods
    
    /// The size of the MetalKit View has changed
    ///
    /// - Parameters:
    ///   - view:         the MetalKit View
    ///   - size:         its new size
    ///
    public func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        // draw(in:) samples the current height in points without resetting history.
    }
    /// Draw lines colored by the Gradient texture
    ///
    /// - Parameter view: the MetalKit view
    ///
    public func draw(in view: MTKView) {
        
        // The shader divides by (line count - 1). SwiftUI may temporarily
        // propose an empty or single-row view during layout or teardown.
        let height = view.bounds.height
        guard height.isFinite, height >= 2, view.bounds.width > 0 else { return }
        _isDrawing.wait()
        var constants = _constants
        if offsetsDirty {
            updateDisplayOffsets()
            offsetsDirty = false
        }
        let offsets = displayOffsets
        _isDrawing.signal()
        guard constants.numberOfBufferLines > 1 else { return }
        constants.numberOfScreenLines = UInt16(min(height, CGFloat(constants.numberOfBufferLines)))

        guard let buffer = _commandQueue.makeCommandBuffer(),
              let desc = view.currentRenderPassDescriptor,
              let drawable = view.currentDrawable else { return }
        desc.colorAttachments[0].loadAction = .clear
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: desc) else { return }
        encoder.pushDebugGroup("Draw")
        
        // set the pipeline state
        encoder.setRenderPipelineState(_pipelineState)
        
        // bind the buffers
        encoder.setVertexBuffer(_intensityBuffer, offset: 0, index: 0)
        encoder.setVertexBuffer(_binDataBuffer, offset: 0, index: 1)
        encoder.setVertexBytes(&constants, length: MemoryLayout<Constants>.size, index: 2)
        offsets.withUnsafeBytes { bytes in
            if let address = bytes.baseAddress {
                encoder.setVertexBytes(address, length: bytes.count, index: 3)
            }
        }
        encoder.setFragmentTexture(_gradientTexture, index: 0)
        encoder.setFragmentSamplerState(_gradientSamplerState, index: 0)

        // Each instance is an independent line strip, with no joins between rows.
        encoder.drawPrimitives(type: .lineStrip, vertexStart: 0, vertexCount: kMaxIntensities,
                               instanceCount: Int(constants.numberOfScreenLines))

        // finish encoding commands
        encoder.endEncoding()
        
        // present the drawable to the screen
        buffer.present(drawable)
        
        // finalize rendering & push the command buffer to the GPU
        buffer.commit()
    }
    
    // MARK: - Internal methods
    
    // Each display row references an age in the original circular buffer.
    // Repeated offsets stretch older rows. Skipped offsets are combined by Metal.
    private func updateDisplayOffsets() {
        var offset = 0
        var end = rowLengths[_writeIndex]
        for age in displayOffsets.indices {
            let target = age * secondsPerTick
            while target >= end && offset < Self.historyCapacity {
                offset += 1
                guard offset < Self.historyCapacity else { break }
                let index = (_writeIndex + Self.historyCapacity - offset) % Self.historyCapacity
                let length = rowLengths[index]
                if length == 0 {
                    offset = Self.historyCapacity
                    break
                }
                end += length
            }
            displayOffsets[age] = UInt16(offset)
        }
    }

    func setTimeSpacing(_ seconds: Int) {
        _isDrawing.wait()
        defer { _isDrawing.signal() }
        // Start the new cadence here so a shorter interval cannot create phantom gaps.
        if rowStart != nil { rowStart = ProcessInfo.processInfo.systemUptime }
        secondsPerTick = seconds
        offsetsDirty = true
    }

    func resetHistory() {
        _isDrawing.wait()
        defer { _isDrawing.signal() }
        _constants.numberOfBufferLines = UInt16(Self.historyCapacity)
        _constants.binsPerLine = UInt16(kMaxIntensities)
        _constants.topLineIndex = 0
        _constants.startingFrequency = Float(_params.start)
        _constants.endingFrequency = Float(_params.end)
        _writeIndex = 0
        rowLengths = [Int](repeating: 0, count: Self.historyCapacity)
        offsetsDirty = true
        rowStart = nil
        memset(_binDataBuffer.contents(), 0, _binDataBuffer.length)
    }
    /// Setup persistent objects & state
    ///
    // Only the setup task owns the renderer until both delegates are installed.
    @concurrent
    func setup(device: MTLDevice) async throws {
        _pipelineState = try await MetalPipelineCache.shared.pipeline(for: .waterfall, device: device)
        try Task.checkCancellation()
        _device = device
        makeIntensityBuffer(device: device)
        makeBinDataBuffer(device: device)
        makeGradient(device: device)
        makeCommandQueue(device: device)
    }
    
    /// Set the Metal view clear color
    ///
    /// - Parameter color:        an NSColor
    ///
    func clearColor(_ color: NSColor) {
        _metalView.clearColor = MTLClearColorMake(Double(color.redComponent),
                                                  Double(color.greenComponent),
                                                  Double(color.blueComponent),
                                                  Double(color.alphaComponent) )
    }

    // MARK: - Private methods
    
    private func makeIntensityBuffer(device: MTLDevice) {
        // create the buffer at it's maximum size
        let size = Self.historyCapacity * kMaxIntensities * MemoryLayout<Intensity>.stride
        _intensityBuffer = device.makeBuffer(length: size, options: [.storageModeShared])
    }
    
    private func makeBinDataBuffer(device: MTLDevice) {
        // create the buffer at it's maximum size
        let size = Self.historyCapacity * MemoryLayout<BinData>.stride
        _binDataBuffer = device.makeBuffer(length: size, options: [.storageModeShared])
    }
    
    private func makeGradient(device: MTLDevice) {
        // define a 1D texture for a Gradient
        let textureDescriptor = MTLTextureDescriptor()
        textureDescriptor.textureType = .type1D
        textureDescriptor.pixelFormat = .bgra8Unorm
        textureDescriptor.width = kGradientSize
        textureDescriptor.usage = [.shaderRead]
        _gradientTexture = device.makeTexture(descriptor: textureDescriptor)
        
        // create a gradient Sampler state
        let samplerDescriptor = MTLSamplerDescriptor()
        samplerDescriptor.sAddressMode = .clampToEdge
        samplerDescriptor.tAddressMode = .clampToEdge
        samplerDescriptor.minFilter = .nearest
        samplerDescriptor.magFilter = .nearest
        _gradientSamplerState = device.makeSamplerState(descriptor: samplerDescriptor)
    }
    
    private func makeCommandQueue(device: MTLDevice) {
        // create a Command Queue object
        _commandQueue = device.makeCommandQueue()
    }
    
    func setGradient(_ array: [UInt8]) {
        // copy the Gradient data into the texture
        let region = MTLRegionMake1D(0, kGradientSize)
        _gradientTexture!.replace(region: region, mipmapLevel: 0, withBytes: array, bytesPerRow: kGradientSize * MemoryLayout<Float>.size)
    }
}

// MARK: - WaterfallStreamHandler protocol methods
//

extension WaterfallRenderer: StreamHandler {
    
    //  frame Layout: (see xLib6000 WaterfallFrame)
    //
    //  public private(set) var firstBinFreq      : CGFloat   = 0.0               // Frequency of first Bin (Hz)
    //  public private(set) var binBandwidth      : CGFloat   = 0.0               // Bandwidth of a single bin (Hz)
    //  public private(set) var lineDuration      = 0                             // Duration of this line (ms)
    //  public private(set) var numberOfBins      = 0                             // Number of bins
    //  public private(set) var height            = 0                             // Height of frame (pixels)
    //  public private(set) var receivedFrame     = 0                             // Time code
    //  public private(set) var autoBlackLevel    : UInt32 = 0                    // Auto black level
    //  public private(set) var totalBins         = 0                             //
    //  public private(set) var startingBin       = 0                             //
    //  public var bins                           = [UInt16]()                    // Array of bin values
    //
    
    /// Process the UDP Stream Data for the Waterfall
    ///
    ///   StreamHandler protocol, executes on the streamQ
    ///
    /// - Parameter streamFrame:        a Waterfall frame
    ///
    public func streamHandler<T>(_ streamFrame: T) {
        
        guard let streamFrame = streamFrame as? WaterfallFrame else { return }
        let count = streamFrame.binsInThisFrame
        guard count > 0, count <= kMaxIntensities, count <= streamFrame.bins.count else { return }

        _isDrawing.wait()
        defer { _isDrawing.signal() }
        guard _constants.numberOfBufferLines != 0 else { return }

        let now = ProcessInfo.processInfo.systemUptime
        let metadata = _binDataBuffer.contents().assumingMemoryBound(to: BinData.self)
        var newRow = rowStart == nil
        if let start = rowStart {
            // Advance on a fixed timeline so frame jitter cannot accumulate as drift.
            let elapsed = Int((now - start) / rowDuration)
            if elapsed > 0 {
                for _ in 0..<min(elapsed, Self.historyCapacity) {
                    _writeIndex = (_writeIndex + 1) % Self.historyCapacity
                    metadata[_writeIndex] = BinData()
                    rowLengths[_writeIndex] = secondsPerTick
                }
                rowStart = start + Double(elapsed) * rowDuration
                newRow = true
            }
        } else {
            rowStart = now
        }

        if newRow {
            rowLengths[_writeIndex] = secondsPerTick
            offsetsDirty = true
        }

        let first = Float(streamFrame.firstBinFreq)
        let bandwidth = Float(streamFrame.binBandwidth)
        let previous = metadata[_writeIndex]
        let intensities = _intensityBuffer.contents().assumingMemoryBound(to: UInt16.self)
            .advanced(by: _writeIndex * kMaxIntensities)
        // Combine only frames with matching frequency bins.
        if newRow || previousBinCount != count || previous.firstBinFrequency != first || previous.binBandwidth != bandwidth {
            streamFrame.bins.withUnsafeBufferPointer { bins in
                if let source = bins.baseAddress { intensities.update(from: source, count: count) }
            }
            if count < kMaxIntensities {
                memset(intensities + count, 0, (kMaxIntensities - count) * MemoryLayout<UInt16>.stride)
            }
        } else {
            for index in 0..<count {
                intensities[index] = max(intensities[index], streamFrame.bins[index])
            }
        }
        previousBinCount = count
        metadata[_writeIndex] = BinData(firstBinFrequency: first, binBandwidth: bandwidth)
        _constants.topLineIndex = UInt16(_writeIndex)
        _constants.startingFrequency = Float(_params.start)
        _constants.endingFrequency = Float(_params.end)
        _constants.blackLevel = _params.waterfall.autoBlackEnabled ? UInt16(streamFrame.autoBlackLevel) : UInt16((Float(_params.waterfall.blackLevel) / 100.0) * Float(UInt16.max))
        _constants.colorGain = UInt16(_params.waterfall.colorGain)
    }
}
