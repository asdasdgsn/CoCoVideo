import Foundation
import AVFoundation
import CoreVideo
import VideoToolbox

func encoderError(_ text:String)->NSError {NSError(domain:"CorridorKey",code:1,userInfo:[NSLocalizedDescriptionKey:text])}
@main struct CorridorEncoder {
 static func main() async {
  do {try await run()} catch {FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8));exit(1)}
 }
 static func run() async throws {
  let args=CommandLine.arguments
  guard args.count>=3 else {throw encoderError("缺少视频路径")}
  let asset=AVURLAsset(url:URL(fileURLWithPath:args[2]))
  guard let track=try await asset.loadTracks(withMediaType:.video).first else {throw encoderError("没有视频轨道")}
  let range=try await track.load(.timeRange)
  let segments=try await track.load(.segments)
  var start=segments.filter{!$0.isEmpty}.map{$0.timeMapping.target.start}.min() ?? range.start
  if args[1]=="inspect" {
   let size=try await track.load(.naturalSize),t=try await track.load(.preferredTransform)
   let rect=CGRect(origin:.zero,size:size).applying(t)
   let value:[String:Any]=["width":Int(abs(rect.width).rounded()),"height":Int(abs(rect.height).rounded()),"duration":CMTimeSubtract(range.end,start).seconds,"start":start.seconds]
   FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject:value));return
  }
  guard [8,9,10].contains(args.count),args[1]=="encode",let width=Int(args[4]),let height=Int(args[5]),let fps=Int(args[6]),width>0,height>0,width<=16384,height<=16384,[25,30].contains(fps),["hevc","prores"].contains(args[7]) else {throw encoderError("编码参数无效")}
  if args.count>=9 {
   guard let offset=Double(args[8]),offset.isFinite,offset>=0 else {throw encoderError("裁切起点无效")}
   start=CMTimeAdd(start,CMTime(seconds:offset,preferredTimescale:60000))
  }
  let alphaMode=args.count==10 ? args[9]:"straight"
  guard ["straight","premultiplied"].contains(alphaMode) else {throw encoderError("透明合成模式无效")}
  let output=URL(fileURLWithPath:args[3])
  let temporary=output.deletingLastPathComponent().appendingPathComponent("corridor-"+UUID().uuidString+".mov")
  defer {try? FileManager.default.removeItem(at:temporary)}
  let writer=try AVAssetWriter(outputURL:temporary,fileType:.mov)
  var settings:[String:Any]=[AVVideoCodecKey:args[7]=="hevc" ? AVVideoCodecType.hevcWithAlpha:AVVideoCodecType.proRes4444,AVVideoWidthKey:width,AVVideoHeightKey:height]
  if args[7]=="hevc" {settings[AVVideoCompressionPropertiesKey]=[kVTCompressionPropertyKey_TargetQualityForAlpha as String:1.0]}
  let input=AVAssetWriterInput(mediaType:.video,outputSettings:settings)
  input.expectsMediaDataInRealTime=false
  let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,kCVPixelBufferIOSurfacePropertiesKey as String:[:]])
  guard writer.canAdd(input) else {throw encoderError("系统不支持所选透明编码")}
  writer.add(input);guard writer.startWriting() else {throw writer.error ?? encoderError("编码器启动失败")}
  writer.startSession(atSourceTime:.zero)
  var count:Int64=0
  let frameSize=width*height*4
  while true {
   var data=Data();data.reserveCapacity(frameSize)
   while data.count<frameSize {
    guard let chunk=try FileHandle.standardInput.read(upToCount:frameSize-data.count),!chunk.isEmpty else {break}
    data.append(chunk)
   }
   if data.isEmpty {break}
   guard data.count==frameSize else {writer.cancelWriting();throw encoderError("接收到不完整的透明帧")}
   try autoreleasepool {
    while !input.isReadyForMoreMediaData {
     if writer.status == .failed {throw writer.error ?? encoderError("编码失败")}
     Thread.sleep(forTimeInterval:0.005)
    }
    guard let pool=adaptor.pixelBufferPool else {throw encoderError("无法创建编码缓存")}
    var buffer:CVPixelBuffer?
    guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&buffer)==kCVReturnSuccess,let buffer else {throw encoderError("编码内存不足")}
    CVPixelBufferLockBaseAddress(buffer,[])
    let dst=CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to:UInt8.self),stride=CVPixelBufferGetBytesPerRow(buffer)
    data.withUnsafeBytes { raw in
     let src=raw.bindMemory(to:UInt8.self)
     for y in 0..<height {for x in 0..<width {
      let i=(y*width+x)*4,j=y*stride+x*4
      let scale:Float=alphaMode=="premultiplied" ? Float(src[i+3])/255:1
      dst[j]=UInt8((Float(src[i+2])*scale).rounded());dst[j+1]=UInt8((Float(src[i+1])*scale).rounded())
      dst[j+2]=UInt8((Float(src[i])*scale).rounded());dst[j+3]=src[i+3]
     }}
    }
    CVPixelBufferUnlockBaseAddress(buffer,[])
    CVBufferSetAttachment(buffer,kCVImageBufferCGColorSpaceKey,CGColorSpace(name:CGColorSpace.sRGB)!, .shouldPropagate)
    CVBufferSetAttachment(buffer,kCVImageBufferColorPrimariesKey,kCVImageBufferColorPrimaries_ITU_R_709_2,.shouldPropagate)
    CVBufferSetAttachment(buffer,kCVImageBufferTransferFunctionKey,kCVImageBufferTransferFunction_sRGB,.shouldPropagate)
    CVBufferSetAttachment(buffer,kCVImageBufferYCbCrMatrixKey,kCVImageBufferYCbCrMatrix_ITU_R_709_2,.shouldPropagate)
    CVBufferSetAttachment(buffer,kCVImageBufferAlphaChannelModeKey,kCVImageBufferAlphaChannelMode_StraightAlpha,.shouldPropagate)
    guard adaptor.append(buffer,withPresentationTime:CMTime(value:count,timescale:Int32(fps))) else {throw writer.error ?? encoderError("帧写入失败")}
    count+=1
   }
  }
  guard count>0 else {writer.cancelWriting();throw encoderError("没有收到模型输出帧")}
  let end=CMTime(value:count,timescale:Int32(fps))
  input.markAsFinished();writer.endSession(atSourceTime:end);await writer.finishWriting()
  guard writer.status == .completed else {throw writer.error ?? encoderError("透明视频未完成编码")}
  // Native passthrough retains the HEVC auxiliary-alpha layer and original audio timing.
  let encoded=AVURLAsset(url:temporary),composition=AVMutableComposition()
  guard let video=try await encoded.loadTracks(withMediaType:.video).first,let target=composition.addMutableTrack(withMediaType:.video,preferredTrackID:kCMPersistentTrackID_Invalid) else {throw encoderError("无法封装透明视频")}
  try target.insertTimeRange(CMTimeRange(start:.zero,duration:end),of:video,at:.zero)
  let wanted=CMTimeRange(start:start,duration:end)
  for audio in try await asset.loadTracks(withMediaType:.audio) {
   let slice=CMTimeRangeGetIntersection(try await audio.load(.timeRange),otherRange:wanted)
   if slice.duration.seconds>0,let dest=composition.addMutableTrack(withMediaType:.audio,preferredTrackID:kCMPersistentTrackID_Invalid) {try dest.insertTimeRange(slice,of:audio,at:CMTimeSubtract(slice.start,start))}
  }
  guard let mux=AVAssetExportSession(asset:composition,presetName:AVAssetExportPresetPassthrough) else {throw encoderError("无法创建封装器")}
  mux.outputURL=output;mux.outputFileType = .mov;mux.timeRange=CMTimeRange(start:.zero,duration:end)
  await mux.export();guard mux.status == .completed else {throw mux.error ?? encoderError("音频封装失败")}
 }
}
