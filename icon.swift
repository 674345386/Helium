import AppKit
let folder="stage/Helium.iconset"
try FileManager.default.createDirectory(atPath:folder,withIntermediateDirectories:true)
func rgb(_ r:CGFloat,_ g:CGFloat,_ b:CGFloat,_ a:CGFloat=1)->NSColor {NSColor(srgbRed:r,green:g,blue:b,alpha:a)}
for n in [16,32,128,256,512] {
 for s in [1,2] {
    let d=n*s
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:d,pixelsHigh:d,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let g=NSGraphicsContext(bitmapImageRep:rep)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=g
    g.cgContext.scaleBy(x:CGFloat(d)/1024,y:CGFloat(d)/1024)
    let path=NSBezierPath(roundedRect:CGRect(x:95,y:95,width:834,height:834),xRadius:192,yRadius:192)
    path.addClip()
    NSGradient(colors:[rgb(0.11,0.019,0.07),rgb(0.25,0.015,0.14),rgb(0.34,0.05,0.33)])!.draw(in:path,angle:-105)
    let halo=NSBezierPath(ovalIn:CGRect(x:210,y:246,width:604,height:538))
    for w in stride(from:220,through:10,by:-10) {
        NSGradient(colors:[rgb(1,0.55,0.72,0.065),rgb(0.78,0.45,0.95,0.052)])!.draw(in:NSBezierPath(ovalIn:CGRect(x:235-w/2,y:218-w/2,width:554+w,height:w+58)),angle:0)
        rgb(1,0.52,0.84,CGFloat(0.016+0.062*(1-Double(w)/220))).setStroke()
        halo.lineWidth=CGFloat(w)*0.75
        halo.stroke()
    }
    halo.lineWidth=CGFloat(n<64 ? 36:20)
    rgb(1,0.955,1).setStroke()
    halo.stroke()
    NSGraphicsContext.restoreGraphicsState()
    let pathName=folder+"/icon_\(n)x\(n)"+(s==1 ? "":"@2x")+".png"
    try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:pathName))
 }
}
