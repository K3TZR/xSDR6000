//
//  AppExtensions.swift
//  xSDR6000
//
//  Created by Douglas Adams on 9/22/15.
//  Copyright © 2015 Douglas Adams. All rights reserved.
//

// Shares menu, control, and drawing helpers across the AppKit portions of the interface.

import Cocoa

typealias NCtr = NotificationCenter

extension NSBezierPath {
    
    /// Draw a Horizontal line
    ///
    /// - Parameters:
    ///   - y:            y-position of the line
    ///   - x1:           starting x-position
    ///   - x2:           ending x-position
    ///
    func hLine(at y: CGFloat, fromX: CGFloat, toX: CGFloat) {
        move( to: CGPoint( x: fromX, y: y ) )
        line( to: CGPoint( x: toX, y: y ) )
    }
    /// Draw a Vertical line
    ///
    /// - Parameters:
    ///   - x:            x-position of the line
    ///   - y1:           starting y-position
    ///   - y2:           ending y-position
    ///
    func vLine(at x: CGFloat, fromY: CGFloat, toY: CGFloat) {
        move( to: CGPoint( x: x, y: fromY) )
        line( to: CGPoint( x: x, y: toY ) )
    }
    
    /// Stroke and then Remove all points
    ///
    func strokeRemove() {
        stroke()
        removeAllPoints()
    }
}

extension NSColor {
    // return a float4 version of an rgba NSColor
    var float4Color: SIMD4<Float> { return SIMD4<Float>( Float(self.redComponent),
                                                         Float(self.greenComponent),
                                                         Float(self.blueComponent),
                                                         Float(self.alphaComponent))
    }
}

extension Float {
    // return the Power value of a Dbm (1 watt) value
    var powerFromDbm: Float {
        return Float( pow( Double(10.0), Double( (self - 30.0)/10.0) ) )
    }
}

extension URL {
    /// setup the Support folders
    ///
    static var appSupport: URL { return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first! }
    static var logs: URL { return createAsNeeded("net.k3tzr." + AppDelegate.kAppName + "/Logs") }
    
    static func createAsNeeded(_ folder: String) -> URL {
        let fileManager = FileManager.default
        let folderUrl = appSupport.appendingPathComponent( folder )
        
        // does the folder exist?
        if fileManager.fileExists( atPath: folderUrl.path ) == false {
            
            // NO, create it
            do {
                try fileManager.createDirectory( at: folderUrl, withIntermediateDirectories: true, attributes: nil)
            } catch let error as NSError {
                fatalError("Error creating App Support folder: \(error.localizedDescription)")
            }
        }
        return folderUrl
    }
}

extension Bundle {
    static func parsePlist(_ name: String, bundle: Bundle) -> [[String: String]] {
        var arrayOfDict = NSArray()
        // check if plist data available
       if let plistURL = bundle.url(forResource: name, withExtension: "plist") {
        arrayOfDict = NSArray(contentsOf: plistURL) ?? arrayOfDict
       }
        if let array = arrayOfDict as? [[String: String]] {
            return array
        }
        fatalError("Unable to return array of dictionary")
    }
}

extension URLSession {
    func synchronousDataTask(with urlRequest: URLRequest) -> (Data?, Error?) {
        var data: Data?
        var error: Error?
        
        let semaphore = DispatchSemaphore(value: 0)
        
        let dataTask = self.dataTask(with: urlRequest) {
            data = $0
            error = $2
            
            semaphore.signal()
        }
        dataTask.resume()
        
        _ = semaphore.wait(timeout: .distantFuture)
        
        return (data, error)
    }
}
