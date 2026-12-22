// One tab's background work: building its list file and ranking it.
//
// Launcher.qml makes one of these per provider, so a slow tab (Files: a
// few seconds to list ~400k paths) never holds up another. A tab you have
// left keeps working in the background, and the launcher ignores its
// results unless you come back to it.
import QtQuick
import Quickshell.Io

Item {
    id: jobs

    required property var provider
    required property string listFile
    required property string storeFile

    // Ranked rows for the last rank() call: [{ key, icon, title, subtitle }].
    signal ranked(var rows)
    // A relist finished and the list file was replaced.
    signal listed

    // When the list file was last rebuilt (ms since the epoch); 0 = not
    // since Quickshell started.
    property real listedAt: 0
    readonly property bool listing: listProc.running

    // Rebuild the list file. Asked again while a rebuild runs, it lets that
    // one finish: it started moments ago, so its list is fresh enough.
    function relist() {
        if (listProc.running)
            return;
        // Written to a temporary file and moved into place, so a rank of
        // the old list (cached tabs rank while relisting) never reads a
        // half-written file. Then rank once with no query, which makes
        // launcher-rank build its sorted cache of the new list here in the
        // background rather than on the next keystroke.
        listProc.command = ["sh", "-c", `
            mkdir -p "$(dirname "$2")"
            "$1" list > "$2.tmp.$$" && mv -f "$2.tmp.$$" "$2" || { rm -f "$2.tmp.$$"; exit 1; }
            launcher-rank filter "$2" "" "$3" > /dev/null`,
            "sh", provider.command, listFile, storeFile];
        listProc.running = true;
    }

    // Rank the list for `query`. Called again while ranking, the newest
    // query runs once the current one finishes, so the last keystroke
    // always gets ranked and older ones are skipped.
    property string query: ""
    function rank(text) {
        query = text;
        if (rankProc.running)
            rankProc.stale = true;
        else
            startRank();
    }

    function startRank() {
        rankProc.command = ["launcher-rank", "filter", listFile, query, storeFile];
        rankProc.running = true;
    }

    function parseRows(text) {
        return text.split("\n").filter(line => line !== "").map(line => {
            const [key, icon, title, subtitle] = line.split("\t");
            return { key, icon, title, subtitle };
        });
    }

    Process {
        id: listProc
        onExited: exitCode => {
            if (exitCode === 0)
                jobs.listedAt = Date.now();
            jobs.listed();
        }
    }

    Process {
        id: rankProc
        property bool stale: false

        stdout: StdioCollector {
            onStreamFinished: {
                if (!rankProc.stale)
                    jobs.ranked(jobs.parseRows(text));
            }
        }
        onExited: {
            if (stale) {
                stale = false;
                jobs.startRank();
            }
        }
    }
}
