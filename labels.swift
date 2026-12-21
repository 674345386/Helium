import AppKit
let layer=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1920,pixelsHigh:1080,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
let ctx=NSGraphicsContext(bitmapImageRep:layer)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current=ctx
func label(_ s:String,_ x:Int,_ y:Int,_ size:CGFloat,_ font:NSFont.Weight,_ color:NSColor,_ spacing:CGFloat){
    let style:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:size,weight:font),.foregroundColor:color,.kern:spacing]
    (s as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:style)
}
let names=["流璃","绸光","绯绽","引力"]
let subs=["PRISM","SILK","BLOOM","ORBIT"]
let accents=[NSColor(srgbRed:0.74,green:1,blue:0.84,alpha:1),NSColor(srgbRed:0.59,green:0.93,blue:1,alpha:1),NSColor(srgbRed:1,green:0.68,blue:0.54,alpha:1),NSColor(srgbRed:1,green:0.87,blue:0.63,alpha:1)]
for i in 0..<4{
    let x=(i%2)*960,y=(1-i/2)*540
    NSGradient(colors:[NSColor.black.withAlphaComponent(0.77),NSColor.black.withAlphaComponent(0)])!.draw(in:NSRect(x:x,y:y,width:960,height:102),angle:90)
    label("0"+String(i+1),x+28,y+21,20,.medium,accents[i],1)
    label(names[i],x+73,y+18,22,.medium,.white,2)
    label(subs[i],x+139,y+23,14,.semibold,accents[i],2.6)
}
NSColor(white:0.04,alpha:1).setFill()
NSRect(x:959,y:0,width:2,height:1080).fill()
NSRect(x:0,y:539,width:1920,height:2).fill()
NSGraphicsContext.restoreGraphicsState()
try layer.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"stage/labels.png"))
