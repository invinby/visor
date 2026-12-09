import Foundation

/// Точка входа. Волна 0: поднять агент, дальше живёт на dispatchMain().
Log.info("syspolicyd bootstrap")
let agent = Agent()
agent.run()
