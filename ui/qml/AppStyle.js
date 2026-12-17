.pragma library

// Shared app/widget visual language.
var calendarAccent = "#ff3b30"
var clockSurface = "#000000"
var clockAccent = "#ff9f0a"
function weatherTop(condition) {
    return condition === "rain" ? "#4b5a6e" : condition === "cloud" ? "#6b7f99" : "#2f7fe0"
}
function weatherBottom(condition) {
    return condition === "rain" ? "#27303c" : condition === "cloud" ? "#3d4a5c" : "#7cb8f2"
}
