import Foundation

/// Точка входа: анти-анализ, проверка запуска, детект инструментов, старт агента.
AntiAnalysis.denyAttach()
AntiAnalysis.ensureLaunchedByLaunchd()
Log.info("\(Env.appName) bootstrap mode=\(Env.mode) bin=\(Env.binaryPath)")
AntiAnalysis.reportAnalyzers()
let agent = Agent()
agent.run()
