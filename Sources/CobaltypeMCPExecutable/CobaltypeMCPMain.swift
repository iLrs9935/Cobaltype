import Foundation
import CobaltypeMCP

@main
struct CobaltypeMCPMain {
    static func main() async {
        let server = CobaltypeMCPServer()
        await server.runStdio()
    }
}
