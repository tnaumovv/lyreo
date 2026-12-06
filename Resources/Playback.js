// Invoked by macOS osascript after the user chooses a source in Overtone.
function run(argv) {
    const source = argv[0];
    try {
        const action = argv[1] || null;
        const expectedID = argv[2];
        const result = source === "spotify" || source === "appleMusic"
            ? readDesktopPlayer(source, action, expectedID)
            : readBrowser(source, action, expectedID);
        return JSON.stringify(result);
    } catch (error) {
        return JSON.stringify(playbackError(error, source));
    }
}

function playbackError(error, source) {
    const message = String(error.message || error);
    const number = Number(error.errorNumber || error.number);
    if (number === -1743 || /not autho[rz]i[sz]ed to send apple events|-1743/i.test(message)) {
        return {status: "automation"};
    }
    if ((source === "chrome" || source === "safari") && /JavaScript from Apple Events|JavaScript through AppleScript|JavaScript.*disabled/i.test(message)) {
        return {status: "browserSetting"};
    }
    return {status: "unavailable"};
}

function readDesktopPlayer(source, action, expectedID) {
    const appleMusic = source === "appleMusic";
    const player = Application(appleMusic ? "com.apple.Music" : "com.spotify.client");
    if (!player.running()) return {status: "closed"};
    const state = String(player.playerState()).toLowerCase();
    if (state !== "playing" && state !== "paused") return {status: "idle"};

    const track = player.currentTrack;
    const title = track.name();
    if (!title) return {status: "idle"};
    const artist = String(track.artist() || "");
    const album = String(track.album() || "");
    const duration = Number(track.duration()) / (appleMusic ? 1 : 1000);
    const nativeID = appleMusic ? track.persistentID() : track.id();
    const validID = nativeID && !/^0+$/.test(String(nativeID));
    const id = validID ? String(nativeID) : [title, artist, album, Math.round(duration)].join("|");
    if (action) {
        if (expectedID !== id) return {status: "idle"};
        switch (action) {
        case "toggle": player.playpause(); break;
        case "next": player.nextTrack(); break;
        case "previous": player.previousTrack(); break;
        case "forward":
        case "back":
            player.playerPosition = Math.max(0, Math.min(duration, Number(player.playerPosition()) + (action === "forward" ? 15 : -15)));
            break;
        default: return {status: "unavailable"};
        }
        return {status: "accepted"};
    }
    let artworkURL = null;
    if (!appleMusic) {
        try { artworkURL = String(track.artworkUrl() || "") || null; } catch (_) {}
    }

    return {
        status: "track",
        id: id,
        title: String(title),
        artist: artist,
        album: album,
        artworkURL: artworkURL,
        duration: duration,
        position: Number(player.playerPosition()),
        rate: state === "playing" ? 1 : 0
    };
}

function readBrowser(source, action, expectedID) {
    const chrome = source === "chrome";
    const browser = Application(chrome ? "com.google.Chrome" : "com.apple.Safari");
    if (!browser.running()) return {status: "closed"};

    const script = "(" + readYouTubePage.toString() + ")()";
    const accepted = /^https:\/\/(?:(?:www|m|music)\.)?youtube\.com\/(?:watch(?:[?#]|$)|shorts\/)/i;
    const windows = browser.windows().slice(0, 4);
    let selected = null;
    let selectedTab = null;
    function dispatch(tab, value) {
        if (!action) return value;
        const command = "(" + readYouTubePage.toString() + ")(" +
            JSON.stringify(action) + "," + JSON.stringify(expectedID) + ")";
        const response = chrome ? tab.execute({javascript: command}) : browser.doJavaScript(command, {in: tab});
        return JSON.parse(String(response));
    }
    let issue = null;
    let checked = 0;
    scan: for (const window of windows) {
        if (chrome && window.mode() !== "normal") continue;
        const current = chrome ? window.activeTab : window.currentTab;
        const tabs = [current].concat(window.tabs());
        for (const tab of tabs) {
            let url;
            try { url = String(tab.url() || ""); } catch (_) { continue; }
            if (!accepted.test(url)) continue;
            if (++checked > 10) break scan;
            try {
                const raw = chrome
                    ? tab.execute({javascript: script})
                    : browser.doJavaScript(script, {in: tab});
                if (!raw) continue;
                const value = JSON.parse(String(raw));
                if (value.status !== "track") continue;
                if (action && value.id !== expectedID) continue;
                if (!selected || value.rate > 0) {
                    selected = value;
                    selectedTab = tab;
                }
                if (value.rate > 0) break scan;
            } catch (error) {
                const failure = playbackError(error, source);
                if (!issue || failure.status !== "unavailable") issue = failure;
            }
        }
    }
    return selectedTab ? dispatch(selectedTab, selected) : issue || {status: "idle"};
}

function readYouTubePage(action, expectedID) {
    const allowed = ["www.youtube.com", "m.youtube.com", "music.youtube.com", "youtube.com"];
    if (!allowed.includes(location.hostname)) return JSON.stringify({status: "idle"});
    const id = new URLSearchParams(location.search).get("v") ||
        (/^\/shorts\/([^/]+)/.exec(location.pathname) || [])[1];
    if (!id) return JSON.stringify({status: "idle"});
    if (document.querySelector("#movie_player.ad-showing, #movie_player.ad-interrupting")) {
        return JSON.stringify({status: "idle"});
    }

    const videos = Array.from(document.querySelectorAll("video")).filter(video =>
        video.readyState >= 1 && Number.isFinite(video.duration) && video.duration > 0);
    const video = videos.find(video => !video.paused && !video.ended) || videos[0];
    if (!video) return JSON.stringify({status: "idle"});

    if (action) {
        if (id !== expectedID) return JSON.stringify({status: "idle"});
        if (action === "toggle") {
            if (video.paused || video.ended) video.play();
            else video.pause();
        } else if (action === "back" || action === "forward") {
            video.currentTime = Math.max(0, Math.min(video.duration, video.currentTime + (action === "forward" ? 15 : -15)));
        } else if (action === "previous" || action === "next") {
            const previous = action === "previous";
            const selector = location.hostname === "music.youtube.com"
                ? (previous ? "ytmusic-player-bar #previous-button" : "ytmusic-player-bar #next-button")
                : (previous ? ".ytp-prev-button" : ".ytp-next-button");
            const button = document.querySelector(selector);
            if (!button || button.disabled || button.getAttribute("aria-disabled") === "true" || !button.getClientRects().length) {
                return JSON.stringify({status: "unavailable"});
            }
            button.click();
        } else {
            return JSON.stringify({status: "unavailable"});
        }
        return JSON.stringify({status: "accepted"});
    }

    const metadata = navigator.mediaSession && navigator.mediaSession.metadata;
    const content = selector => {
        const element = document.querySelector(selector);
        return element ? (element.content || element.textContent || "").trim() : "";
    };
    const title = (metadata && metadata.title) ||
        content("ytmusic-player-bar .title, h1.ytd-watch-metadata yt-formatted-string") ||
        content("meta[property='og:title']") || document.title;
    const artist = (metadata && metadata.artist) ||
        content("#owner ytd-channel-name a, #upload-info #channel-name a, meta[itemprop='author']") ||
        "";
    const trustedImage = /^https:\/\/(?:i\d*\.ytimg\.com|lh\d+\.googleusercontent\.com|yt3\.ggpht\.com)\//i;
    const width = image => Number(/^\d+/.exec(image.sizes || "")?.[0] || 0);
    const image = [...((metadata && metadata.artwork) || [])]
        .filter(item => trustedImage.test(item.src))
        .sort((first, second) => width(second) - width(first))[0]?.src;
    const poster = content("meta[property='og:image']");
    const artworkURL = image || (trustedImage.test(poster) ? poster : null) ||
        (/^[\w-]{11}$/.test(id) ? "https://i.ytimg.com/vi/" + id + "/hqdefault.jpg" : null);
    return JSON.stringify({
        status: "track",
        id: id,
        title: title,
        artist: artist,
        album: (metadata && metadata.album) || "",
        artworkURL: artworkURL,
        duration: video.duration,
        position: video.currentTime,
        rate: video.paused || video.ended || video.seeking || video.readyState < 3 ? 0 : video.playbackRate
    });
}
