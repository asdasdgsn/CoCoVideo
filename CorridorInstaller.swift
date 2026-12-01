import Foundation
import Combine
import CryptoKit
import Metal

struct CorridorCompatibility {
    let supported:Bool
    let summary:String
    static func evaluate(arm:Bool,major:Int,metal:Bool,memory:UInt64,free:UInt64)->Self {
        if !arm {return Self(supported:false,summary:"需要 Apple Silicon（M1 或更新）；不支持 Intel Mac。")}
        if major<14 || !metal {return Self(supported:false,summary:"需要 macOS 14 或更新，并支持 Metal。")}
        if memory<8*1024*1024*1024 {return Self(supported:false,summary:"统一内存不足 8 GB，无法安装此配置。")}
        if free<6*1024*1024*1024 {return Self(supported:false,summary:"需要至少 6 GB 可用磁盘空间，用于环境、模型和安装缓存。")}
        return Self(supported:true,summary:"兼容 Apple Silicon / Metal · \(memory/1024/1024/1024) GB 内存 · 建议 16 GB 或更多")
    }
}

@MainActor final class CorridorInstaller:ObservableObject {
    @Published var running=false
    @Published var progress=0.0
    @Published var status="尚未开始安装"
    @Published var compatibility=CorridorCompatibility(supported:false,summary:"正在检查兼容性…")
    @Published var accepted=false
    let resources:URL
    let base:URL
    private var active:Process?
    private var cancelled=false
    private var task:Task<Void,Never>?
    static let revision="04503e797060e091f991bc88b85ec61b0b9b862b"
    static let modelHash="0b6b202768725fda9f7953090a705262d9c9276e241360d15218357a27d95580"
    var runtime:URL {base.appendingPathComponent("runtime-"+Self.revision.prefix(12))}
    var logURL:URL {base.appendingPathComponent("installation.log")}
    init(base:URL?=nil,resources:URL?=nil) {
        self.resources=resources ?? Bundle.main.resourceURL!
        self.base=base ?? FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("CoCoVideo/CorridorKey")
        check()
    }
    func check() {
        #if arch(arm64)
        let arm=true
        #else
        let arm=false
        #endif
        let home=FileManager.default.homeDirectoryForCurrentUser
        let free=((try? FileManager.default.attributesOfFileSystem(forPath:home.path)[.systemFreeSize]) as? NSNumber)?.uint64Value ?? 0
        compatibility=CorridorCompatibility.evaluate(arm:arm,major:ProcessInfo.processInfo.operatingSystemVersion.majorVersion,metal:MTLCreateSystemDefaultDevice() != nil,memory:ProcessInfo.processInfo.physicalMemory,free:free)
    }
    func cancel() {
        cancelled=true;task?.cancel()
        if let active,active.isRunning {
            let children=Process();children.executableURL=URL(fileURLWithPath:"/usr/bin/pkill")
            children.arguments=["-TERM","-P",String(active.processIdentifier)]
            try? children.run()
            active.terminate()
        }
        status="正在取消，保留已下载内容以便重试…"
    }
    private func ensureActive() throws {if cancelled || Task.isCancelled {throw CancellationError()}}
    private func run(_ executable:String,_ args:[String],cwd:URL?=nil,env:[String:String]=[:]) async throws {
        try ensureActive()
        let log=try FileHandle(forWritingTo:logURL);try log.seekToEnd()
        defer {try? log.close();active=nil}
        let process=Process();process.executableURL=URL(fileURLWithPath:executable);process.arguments=args
        process.currentDirectoryURL=cwd;process.standardOutput=log;process.standardError=log
        var environment=ProcessInfo.processInfo.environment
        for key in ["PYTHONHOME","PYTHONPATH","UV_PYTHON_PREFERENCE","UV_PROJECT_ENVIRONMENT"] {environment.removeValue(forKey:key)}
        environment.merge(env,uniquingKeysWith:{$1});process.environment=environment
        active=process
        let code:Int32=try await withCheckedThrowingContinuation {continuation in
            process.terminationHandler={p in continuation.resume(returning:p.terminationStatus)}
            do {try process.run()} catch {continuation.resume(throwing:error)}
        }
        try ensureActive()
        guard code==0 else {throw NSError(domain:"CorridorKey 安装",code:Int(code),userInfo:[NSLocalizedDescriptionKey:"当前步骤失败（\(code)）。请检查网络、磁盘空间或查看安装日志后重试。"])}
    }
    nonisolated static func digest(_ file:URL) throws ->String {
        let handle=try FileHandle(forReadingFrom:file);defer{try? handle.close()}
        var hash=SHA256()
        while let data=try handle.read(upToCount:1024*1024),!data.isEmpty {hash.update(data:data)}
        return hash.finalize().map{String(format:"%02x",$0)}.joined()
    }
    private func download(_ url:String,to file:URL,hash:String) async throws {
        try ensureActive()
        if FileManager.default.fileExists(atPath:file.path) {
            let actual=try await Task.detached {try Self.digest(file)}.value
            if actual==hash {return}
            try FileManager.default.removeItem(at:file)
        }
        let partial=file.appendingPathExtension("part")
        if FileManager.default.fileExists(atPath:partial.path),
           try await Task.detached(operation:{try Self.digest(partial)}).value==hash {
            try ensureActive()
            try FileManager.default.moveItem(at:partial,to:file);return
        }
        // Fixed HTTPS release URLs, resumable downloads, and pinned SHA-256 before execution.
        try await run("/usr/bin/curl",["--fail","--location","--proto","=https","--proto-redir","=https","--connect-timeout","30","--speed-time","90","--speed-limit","1024","--retry","3","--continue-at","-","--output",partial.path,url])
        let actual=try await Task.detached {try Self.digest(partial)}.value
        try ensureActive()
        guard actual==hash else {
            try? FileManager.default.removeItem(at:partial)
            throw NSError(domain:"CorridorKey 安装",code:2,userInfo:[NSLocalizedDescriptionKey:"下载校验失败，已丢弃损坏文件。请重试。"])
        }
        try FileManager.default.moveItem(at:partial,to:file)
    }
    func install(completion:@escaping(URL)->Void) {
        guard !running,accepted else {return}
        check();guard compatibility.supported else {status=compatibility.summary;return}
        running=true;cancelled=false;progress=0
        task=Task {
            defer {running=false;active=nil}
            do {
                let fm=FileManager.default,cache=base.appendingPathComponent("downloads"),tools=base.appendingPathComponent("tools")
                for dir in [base,cache,tools,runtime] {try fm.createDirectory(at:dir,withIntermediateDirectories:true)}
                if !fm.fileExists(atPath:logURL.path) {fm.createFile(atPath:logURL.path,contents:nil)}
                let uvTar=cache.appendingPathComponent("uv-0.10.0.tar.gz")
                status="1/5 下载并校验安装工具";progress=0.05
                try await download("https://github.com/astral-sh/uv/releases/download/0.10.0/uv-aarch64-apple-darwin.tar.gz",to:uvTar,hash:"82d4b99dc6ea686695b5ee142ceba03dd3e3eda2b414e94215ab7bce94972fbb")
                try await run("/usr/bin/tar",["-xzf",uvTar.path,"-C",tools.path])
                let sourceTar=cache.appendingPathComponent("source-"+Self.revision+".tar.gz")
                status="2/5 下载并校验 CorridorKey MLX 源码";progress=0.15
                try await download("https://codeload.github.com/nikopueringer/corridorkey-mlx/tar.gz/"+Self.revision,to:sourceTar,hash:"c36283f25426f6cf39f345e6ddeab4b1fb8dd7ec48bd71f34742651c19b30048")
                try await run("/usr/bin/tar",["-xzf",sourceTar.path,"--strip-components=1","-C",runtime.path])
                status="3/5 自动安装独立 Python 与锁定版本依赖";progress=0.3
                let uv=tools.appendingPathComponent("uv-aarch64-apple-darwin/uv")
                let env=["UV_PYTHON_INSTALL_DIR":base.appendingPathComponent("python").path,"UV_CACHE_DIR":base.appendingPathComponent("uv-cache").path,"UV_NO_PROGRESS":"1"]
                try await run(uv.path,["sync","--frozen","--no-dev","--python","3.12","--managed-python"],cwd:runtime,env:env)
                status="4/5 下载并校验模型（约 399 MB），可取消后重试";progress=0.6
                let checkpoint=runtime.appendingPathComponent("checkpoints")
                try fm.createDirectory(at:checkpoint,withIntermediateDirectories:true)
                try await run(runtime.appendingPathComponent(".venv/bin/python").path,[resources.appendingPathComponent("ModelDownload.py").path,checkpoint.appendingPathComponent("corridorkey_mlx.safetensors").path],cwd:runtime)
                status="5/5 检测 Metal 并执行一次模型推理";progress=0.9
                let code="""
                import mlx.core as mx, numpy as np
                from corridorkey_mlx.inference.pipeline import load_model
                from corridorkey_mlx.io.image import preprocess
                assert mx.metal.is_available(), 'Metal unavailable'
                mx.set_memory_limit(6*1024**3);mx.set_cache_limit(512*1024**2)
                model=load_model('checkpoints/corridorkey_mlx.safetensors',img_size=1024,compile=False,slim=True)
                result=model(preprocess(np.zeros((1024,1024,3),np.float32),np.zeros((1024,1024,1),np.float32)))
                mx.eval(result)
                assert result['alpha_final'].shape==(1,1024,1024,1)
                print('CoCoVideo model self-test passed',flush=True)
                """
                try await run(runtime.appendingPathComponent(".venv/bin/python").path,["-c",code],cwd:runtime)
                try ensureActive()
                try Data("Verified source \(Self.revision)\nModel SHA256 \(Self.modelHash)\n".utf8).write(to:runtime.appendingPathComponent("CoCoVideo-ready.txt"),options:.atomic)
                let notice=resources.appendingPathComponent("CorridorKey-Licensing.md")
                if fm.fileExists(atPath:notice.path) {try Data(contentsOf:notice).write(to:runtime.appendingPathComponent("CoCoVideo-Licensing.md"),options:.atomic)}
                progress=1;status="安装完成 · 模型推理验证通过";completion(runtime)
            } catch {
                status=cancelled ? "已取消；再次点击安装可继续下载":"安装失败："+error.localizedDescription
            }
        }
    }
}
