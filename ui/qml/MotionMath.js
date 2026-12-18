.pragma library

function step(value, target, velocity, response, damping, dt) {
    const w = 2 * Math.PI / Math.max(0.05, response)
    const z = Math.min(1, Math.max(0.05, damping))
    const A = value - target
    let x, v
    if (z > 0.999) {
        const B = velocity + w * A, e = Math.exp(-w * dt)
        x = target + e * (A + B * dt)
        v = e * (B - w * (A + B * dt))
    } else {
        const a = z * w, wd = w * Math.sqrt(1 - z * z)
        const B = (velocity + a * A) / wd, e = Math.exp(-a * dt)
        const c = Math.cos(wd * dt), sn = Math.sin(wd * dt)
        x = target + e * (A * c + B * sn)
        v = e * ((B * wd - a * A) * c - (a * B + A * wd) * sn)
    }
    return { value: x, velocity: v }
}
