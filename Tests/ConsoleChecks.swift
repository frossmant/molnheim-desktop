import AppKit
import WebKit

@main @MainActor
struct ConsoleChecks {
    static func main() async throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let manager = ConsoleWindows.shared
        let store = WKWebsiteDataStore.nonPersistent()
        let targets = ["one","two"].map { ConsoleTarget(url:URL(string:"about:blank#"+$0)!,name:$0) }
        for target in targets + [targets[0]] { manager.open(target,cookies:store) }
        let windows = app.windows.filter { $0.title.hasSuffix(" — Console") }
        precondition(windows.count == 2)
        windows[0].setContentSize(NSSize(width:730,height:490))
        precondition(windows[0].frame.width != windows[1].frame.width)
        windows[0].close()
        precondition(windows[1].isVisible)
        manager.closeAll()
        precondition(!windows[1].isVisible)

        let config = WKWebViewConfiguration()
        let source = try String(contentsOfFile:"App/ConsoleToolbar.txt",encoding:.utf8)
        config.userContentController.addUserScript(WKUserScript(source:source,injectionTime:.atDocumentEnd,forMainFrameOnly:true,in:.defaultClient))
        let view = WKWebView(frame:NSRect(x:0,y:0,width:740,height:480),configuration:config)
        view.loadHTMLString("""
        <nav class="navbar"><button class="navbar-toggler"></button>
        <div class="navbar-collapse"><ul class="navbar-nav">
        <li id="dropdownMenuLink"></li><li id="viewMenuLink"></li>
        <li><form id="view_menu"><select id="view_resize">
        <option value="remote">Remote</option><option value="off">Off</option><option value="scale">Fit</option>
        </select><input id="view_only" type="checkbox"></form></li></ul></div></nav>
        <div id="screen"></div>
        <script type="module">
        document.querySelector('#view_menu').addEventListener('change',()=>{
            document.body.dataset.mode=document.querySelector('#view_resize').value
        })
        </script>
        """,baseURL:nil)
        for _ in 0..<100 {
            try await Task.sleep(for:.milliseconds(50))
            if !view.isLoading { break }
        }
        let result = try await view.evaluateJavaScript("""
        (() => {
          const fit = document.getElementById('deck-fit');
          const modes = [document.body.dataset.mode];
          fit.click(); modes.push(document.body.dataset.mode);
          fit.click(); modes.push(document.body.dataset.mode);
          document.querySelector('.deck-readonly').click();
          return modes.join(',') + ',' + document.getElementById('view_only').checked;
        })()
        """)
        precondition(result as? String == "scale,off,scale,true")
        print("Console window and WebKit checks passed")
    }
}
