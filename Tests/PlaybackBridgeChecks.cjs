const {readFileSync} = require("node:fs");
const {runInNewContext} = require("node:vm");
const {join} = require("node:path");
const assert = require("node:assert/strict");
const source = readFileSync(join(__dirname, "..", "Resources", "Playback.js"), "utf8");

function mediaPage({paused = false, ad = false, host = "www.youtube.com", rate = 1, artwork = []} = {}) {
    const video = {readyState: 4, duration: 200.04, currentTime: 31.25, paused, playbackRate: rate};
    return JSON.parse(runInNewContext(source + "\nreadYouTubePage()", {
        location: {hostname: host, pathname: "/watch", search: "?v=example1234"},
        URLSearchParams,
        navigator: {mediaSession: {metadata: {title: "Test Song", artist: "Example Artist", album: "Test Album", artwork}}},
        document: {querySelectorAll: () => [video], querySelector: () => ad ? {} : null}
    }));
}

assert.equal(mediaPage({rate: 1.25}).rate, 1.25);
assert.equal(mediaPage().position, 31.25);
assert.equal(mediaPage({paused: true}).rate, 0);
assert.equal(mediaPage({ad: true}).status, "idle");
assert.equal(mediaPage({host: "example.com"}).status, "idle");
assert.equal(mediaPage().artworkURL, "https://i.ytimg.com/vi/example1234/hqdefault.jpg");
assert.equal(mediaPage({artwork: [
    {src: "https://i.ytimg.com/small.jpg", sizes: "96x96"},
    {src: "http://unrelated.example/cover.jpg", sizes: "2000x2000"},
    {src: "https://lh3.googleusercontent.com/cover", sizes: "512x512"}
]}).artworkURL, "https://lh3.googleusercontent.com/cover");

function browserResult(tabs) {
    const window = {
        mode: () => "normal",
        activeTab: {url: () => "https://example.com/", execute: () => { throw Error("unexpected tab"); }},
        tabs: () => tabs
    };
    return JSON.parse(runInNewContext(source + '\nrun(["chrome"])', {
        Application: () => ({running: () => true, windows: () => [window]})
    }));
}

const videoURL = "https://www.youtube.com/watch?v=example";
const tabs = [
    {url: () => videoURL, execute: () => JSON.stringify(mediaPage({paused: true}))},
    {url: () => "https://www.youtube.com/watch?v=stale", execute: () => { throw Error("tab was closed"); }},
    {url: () => videoURL, execute: () => JSON.stringify(mediaPage())}
];
assert.equal(browserResult(tabs).rate, 1);
assert.equal(browserResult([{
    url: () => videoURL,
    execute: () => { throw Error("Executing JavaScript through AppleScript is turned off."); }
}]).status, "browserSetting");

const result = JSON.parse(runInNewContext(source + '\nrun(["spotify"])', {
    Application: () => ({
        running: () => true, playerState: () => "playing", playerPosition: () => 18.3,
        currentTrack: {name: () => "Test Song", id: () => "spotify:track:example",
            artworkUrl: () => "https://i.scdn.co/image/test",
            artist: () => "Example Artist", album: () => "Example Album", duration: () => 200040}
    })
}));
assert.equal(result.duration, 200.04);
assert.equal(result.position, 18.3);
assert.equal(result.artworkURL, "https://i.scdn.co/image/test");
console.log("Playback bridge checks passed, including stale tabs and playback speed.");

function appleMusicResult(state) {
    const currentTrack = {
        name: () => "Local Test Song (Live)",
        persistentID: () => "ABCD1234",
        artist: () => "Test Performer",
        album: () => "Test Record",
        duration: () => 206.442
    };
    return JSON.parse(runInNewContext(source + '\nrun(["appleMusic"])', {
        Application: identifier => {
            assert.equal(identifier, "com.apple.Music");
            return {
                running: () => true,
                playerState: () => state,
                playerPosition: () => 64.373,
                currentTrack
            };
        }
    }));
}

const apple = appleMusicResult("playing");
assert.equal(apple.status, "track");
assert.equal(apple.id, "ABCD1234");
assert.equal(apple.duration, 206.442);
assert.equal(apple.position, 64.373);
assert.equal(apple.rate, 1);
assert.equal(appleMusicResult("paused").rate, 0);
assert.equal(appleMusicResult("stopped").status, "idle");
console.log("Apple Music reports seconds and preserves pause state.");

function desktopCommand(sourceName, action, expectedID, initialPosition = 9) {
    let effect;
    const track = {name: () => "Song", artist: () => "", album: () => "", id: () => "id", persistentID: () => "id",
        duration: () => sourceName === "spotify" ? 20000 : 20};
    const player = {running: () => true, currentTrack: track, playerState: () => "paused",
        playpause: () => { effect = "toggle"; }, previousTrack: () => { effect = "previous"; },
        nextTrack: () => { effect = "next"; },
        get playerPosition() { return () => initialPosition; }, set playerPosition(value) { effect = value; }};
    const reply = JSON.parse(runInNewContext(source + "\nrun(args)", {
        args: [sourceName, action, expectedID], Application: () => player
    }));
    return [reply.status, effect];
}

for (const name of ["spotify", "appleMusic"]) {
    for (const action of ["toggle", "previous", "next"]) {
        assert.deepEqual(desktopCommand(name, action, "id"), ["accepted", action]);
    }
    assert.deepEqual(desktopCommand(name, "next", "stale"), ["idle", undefined]);
    assert.deepEqual(desktopCommand(name, "back", "id"), ["accepted", 0]);
    assert.deepEqual(desktopCommand(name, "forward", "id"), ["accepted", 20]);
}

function youtubeCommand(action, expectedID) {
    const video = {readyState: 4, duration: 22, currentTime: 10, paused: false,
        pause() { this.paused = true; }};
    const result = JSON.parse(runInNewContext(source + "\nreadYouTubePage(action, expectedID)", {
        action, expectedID, URLSearchParams, location: {hostname: "music.youtube.com", search: "?v=test"},
        document: {querySelector: () => null, querySelectorAll: () => [video]}
    }));
    return [result.status, video.currentTime, video.paused];
}
assert.deepEqual(youtubeCommand("toggle", "test"), ["accepted", 10, true]);
assert.deepEqual(youtubeCommand("toggle", "stale"), ["idle", 10, false]);
assert.deepEqual(youtubeCommand("forward", "test"), ["accepted", 22, false]);
assert.deepEqual(youtubeCommand("back", "test"), ["accepted", 0, false]);
assert.deepEqual(youtubeCommand("next", "test"), ["unavailable", 10, false]);
console.log("Transport checks passed for desktop and YouTube, including changed tracks and seek limits.");
