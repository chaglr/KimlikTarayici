import AppKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
let size = 1024
func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor { CGColor(red: CGFloat((hex >> 16) & 255)/255, green: CGFloat((hex >> 8) & 255)/255, blue: CGFloat(hex & 255)/255, alpha: alpha) }
func context(_ n: Int) -> CGContext { let c = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n*4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!; c.translateBy(x: 0, y: CGFloat(n)); c.scaleBy(x: CGFloat(n)/1024, y: -CGFloat(n)/1024); return c }
func save(_ c: CGContext, _ name: String) { let url = URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(name); let d = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!; CGImageDestinationAddImage(d, c.makeImage()!, nil); precondition(CGImageDestinationFinalize(d)) }
func background(_ c: CGContext, dark: Bool = false) { if dark { c.setFillColor(rgb(0x0E1A17)); c.fill(CGRect(x:0,y:0,width:1024,height:1024)) } else { let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [rgb(0x0E1A17),rgb(0x16302A)] as CFArray, locations:[0,1])!; c.drawLinearGradient(g,start:CGPoint(x:512,y:0),end:CGPoint(x:512,y:1024),options:[]) } }
func card(_ c: CGContext) { c.saveGState(); c.translateBy(x:512,y:512); c.rotate(by: -8 * .pi / 180); c.translateBy(x:-512,y:-512); c.setFillColor(rgb(0xF2F5F4)); c.addPath(CGPath(roundedRect:CGRect(x:172,y:512-680*54/85.6/2,width:680,height:680*54/85.6),cornerWidth:44,cornerHeight:44,transform:nil)); c.fillPath(); c.setFillColor(rgb(0x9AA8A4)); c.fillEllipse(in:CGRect(x:264,y:418,width:144,height:144)); for (y,w) in [(438.0,244.0),(494.0,204.0),(550.0,160.0)] { c.addPath(CGPath(roundedRect:CGRect(x:480,y:y,width:w,height:24),cornerWidth:12,cornerHeight:12,transform:nil)); c.fillPath() }; c.restoreGState() }
func beam(_ c: CGContext) { c.saveGState(); c.clip(to:CGRect(x:122,y:543,width:780,height:24)); let g = CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[rgb(0x2EE6B8,0),rgb(0x2EE6B8),rgb(0x2EE6B8),rgb(0x2EE6B8,0)] as CFArray,locations:[0,0.12,0.88,1])!; c.drawLinearGradient(g,start:CGPoint(x:122,y:555),end:CGPoint(x:902,y:555),options:[]); c.restoreGState() }
let b=context(size); background(b); save(b,"background.png")
let d=context(size); background(d,dark:true); save(d,"background-dark.png")
let c=context(size); card(c); save(c,"card.png")
let e=context(size); beam(e); save(e,"beam.png")
for n in [1024,32] { let p=context(n); background(p); card(p); beam(p); save(p,n == 1024 ? "preview.png" : "preview-32.png") }
// Confirm zero alpha outside the two foreground shapes and RGBA storage.
for (name,ctx) in [("card",c),("beam",e)] { let data=ctx.data!.assumingMemoryBound(to:UInt8.self); var zero=0; var partial=0; for i in 0..<(1024*1024) { let a=data[i*4+3]; if a == 0 { zero += 1 }; if a > 0 && a < 255 { partial += 1 } }; print("\(name): \(zero) fully transparent pixels; \(partial) partial-alpha edge/fade pixels") }
