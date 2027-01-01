// The part of a build's events a phone needs when it comes back for the result.

export type KeptEvent = { type: string; [key: string]: unknown };

/** What a phone that comes back needs: the finished steps, the picture, the last values. */
export function keepEvent(kept: KeptEvent[], event: KeptEvent): void {
  if (event.type === "values") {
    const old = kept.findIndex((item) => item.type === "values");
    if (old >= 0) kept.splice(old, 1);
    kept.push(event);
  } else if (event.type === "picture" || ((event.type === "step" || event.type === "tool") && event["state"] !== "running")) {
    kept.push(event);
  }
}
