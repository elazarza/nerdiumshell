import QtQuick
import Quickshell.Io
import waku.services as S

// Runs Nerdium's command-line tools for the shell.
//   theme([...]), nerdium([...])  fire and forget, detached: they survive a reload of the shell
//                                 (setting a theme reloads it)
//   json([...], cb)               waku-theme with -Json; cb gets the parsed result
//   run([...], cb)                waku-theme; cb runs when it exits
//   lines([...], line, cb)        waku-theme; line gets each line it prints, cb runs when it exits
QtObject {
    id: root

    required property string home

    readonly property string themeScript: home + "\\bin\\waku-theme.ps1"
    readonly property string nerdiumScript: home + "\\bin\\nerdium.ps1"

    function ps(script, args) {
        return ["-NoProfile", "-ExecutionPolicy", "Bypass", "-WindowStyle", "Hidden", "-File", script].concat(args);
    }

    function theme(args) {
        return S.Shell.start("powershell.exe", ps(themeScript, args));
    }

    function nerdium(args) {
        return S.Shell.start("powershell.exe", ps(nerdiumScript, args));
    }

    // A console window the user can read (doctor, update).
    function console_(args) {
        const line = ["start", "\"Nerdium\"", "powershell.exe", "-NoProfile", "-ExecutionPolicy", "Bypass", "-NoExit", "-File", "\"" + nerdiumScript + "\""].concat(args).join(" ");
        return S.Shell.command(line);
    }

    function json(args, callback) {
        runner.createObject(root, {
            "command": ["powershell.exe"].concat(ps(themeScript, args.concat(["-Json"]))),
            "parse": true,
            "callback": callback
        });
    }

    function run(args, callback) {
        runner.createObject(root, {
            "command": ["powershell.exe"].concat(ps(themeScript, args)),
            "parse": false,
            "callback": callback
        });
    }

    function lines(args, onLine, callback) {
        reader.createObject(root, {
            "command": ["powershell.exe"].concat(ps(themeScript, args)),
            "onLine": onLine,
            "callback": callback
        });
    }

    property Component reader: Component {
        Process {
            id: lineProc

            property var onLine: null
            property var callback: null

            Component.onCompleted: lineProc.running = true

            stdout: SplitParser {
                onRead: data => lineProc.onLine(data)
            }
            onExited: {
                if (lineProc.callback)
                    lineProc.callback();
                lineProc.destroy();
            }
        }
    }

    // One process per call; it starts itself once its command is set and destroys itself after.
    property Component runner: Component {
        Process {
            id: proc

            property bool parse: false
            property var callback: null

            Component.onCompleted: proc.running = true

            stdout: StdioCollector {
                id: out
            }
            onExited: {
                if (proc.callback) {
                    if (proc.parse) {
                        try {
                            proc.callback(JSON.parse(out.text));
                        } catch (e) {
                            console.warn("nerdium: could not read", proc.command.join(" "), e);
                            proc.callback(null);
                        }
                    } else {
                        proc.callback(out.text);
                    }
                }
                proc.destroy();
            }
        }
    }
}
