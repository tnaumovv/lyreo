const {readFileSync} = require("node:fs");
const {runInNewContext} = require("node:vm");
const {join} = require("node:path");
const assert = require("node:assert/strict");
const source = readFileSync(join(__dirname, "..", "Resources", "Playback.js"), "utf8");

function mediaPage({paused = false, ad = false, host = "www.youtube.com", rate = 1} = {}) {
    const video = {readyState: 4, duration: 200.04, currentTime: 31.25, paused, playbackRate: rate};
    return JSON.parse(runInNewContext(source + "\nreadYouTubePage()", {
        location: {hostname: host, pathname: "/watch", search: "?v=example"},
        URLSearchParams,
        navigator: {mediaSession: {metadata: {title: "Test Song", artist: "Example Artist", album: "Test Album"}}},
        document: {querySelectorAll: () => [video], querySelector: () => ad ? {} : null}
    }));
}

assert.equal(mediaPage({rate: 1.25}).rate, 1.25);
assert.equal(mediaPage().position, 31.25);
assert.equal(mediaPage({paused: true}).rate, 0);
assert.equal(mediaPage({ad: true}).status, "idle");
assert.equal(mediaPage({host: "example.com"}).status, "idle");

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
            artist: () => "Example Artist", album: () => "Example Album", duration: () => 200040}
    })
}));
assert.equal(result.duration, 200.04);
assert.equal(result.position, 18.3);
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
