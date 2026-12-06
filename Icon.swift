import AppKit
let path = CommandLine.arguments[1]
let sizes = [16,32,64,128,256,512,1024]
for size in sizes {
    let n = CGFloat(size)
    let image = NSImage(size:NSSize(width:n,height:n), flipped:false) { rect in
        let tile = NSBezierPath(roundedRect:rect.insetBy(dx:n*0.06,dy:n*0.06),xRadius:n*0.22,yRadius:n*0.22)
        NSColor(calibratedRed:1,green:0.92,blue:0.91,alpha:1).setFill(); tile.fill()
        let emoji = "🎂" as NSString
        let font = NSFont(name:"AppleColorEmoji",size:n*0.64) ?? NSFont.systemFont(ofSize:n*0.64)
        let attributes: [NSAttributedString.Key:Any] = [.font:font]
        let extent = emoji.size(withAttributes:attributes)
        emoji.draw(at:NSPoint(x:(n-extent.width)/2,y:(n-extent.height)/2),withAttributes:attributes)
        return true
    }
    guard let tiff=image.tiffRepresentation,let rep=NSBitmapImageRep(data:tiff),let png=rep.representation(using:.png,properties:[:]) else { fatalError("Icon rendering failed") }
    for base in [16,32,128,256,512] {
        if size == base { try png.write(to:URL(fileURLWithPath:"\(path)/icon_\(base)x\(base).png")) }
        if size == base*2 { try png.write(to:URL(fileURLWithPath:"\(path)/icon_\(base)x\(base)@2x.png")) }
    }
}
