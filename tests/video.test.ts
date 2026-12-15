import { describe, expect, it } from "vitest";
import { durationClock, isVideoFile, videoExtension, videoProblem } from "../src/lib/video";

describe("vídeos do álbum", () => {
  it("aceita vídeo curto e leve", () => {
    expect(videoProblem(12.3, 10 * 1024 * 1024)).toBeNull();
    expect(videoProblem(15.4, 1000)).toBeNull();
  });
  it("recusa vídeo longo, pesado ou ilegível", () => {
    expect(videoProblem(40, 1000)).toMatch(/15 segundos/);
    expect(videoProblem(10, 45 * 1024 * 1024)).toMatch(/30 MB/);
    expect(videoProblem(NaN, 1000)).toMatch(/ler/);
  });
  it("reconhece tipos", () => {
    expect(isVideoFile({ type: "video/quicktime", name: "IMG_1.MOV" })).toBe(true);
    expect(isVideoFile({ type: "", name: "clip.mp4" })).toBe(true);
    expect(isVideoFile({ type: "image/jpeg", name: "a.jpg" })).toBe(false);
    expect(videoExtension({ type: "video/quicktime", name: "x" })).toBe("mov");
    expect(videoExtension({ type: "video/mp4", name: "x" })).toBe("mp4");
  });
  it("mostra a duração", () => {
    expect(durationClock(12.4)).toBe("0:12");
    expect(durationClock(9)).toBe("0:09");
  });
});
