import Foundation

enum GIFImport {
    static func arguments(source:URL,output:URL)->[String] {
        // Decode disposal/compositing with FFmpeg; ignore infinite loop metadata.
        // ProRes 4444 preserves alpha and gives AVFoundation a supported, seekable timeline.
        ["-hide_banner","-loglevel","error","-nostdin","-ignore_loop","1","-i",source.path,
         "-map","0:v:0","-an","-vf","scale=out_color_matrix=bt709,setparams=color_primaries=bt709:color_trc=iec61966-2-1:colorspace=bt709","-colorspace","bt709","-color_primaries","bt709","-color_trc","iec61966-2-1","-movflags","+write_colr","-enc_time_base","1:10000","-video_track_timescale","10000","-fps_mode","vfr","-c:v","prores_ks","-profile:v","4","-alpha_bits","16","-pix_fmt","yuva444p10le","-y",output.path]
    }
}
