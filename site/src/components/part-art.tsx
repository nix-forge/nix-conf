import type { Part } from "@/lib/parts";

export function PartArt({ svg }: { svg: Part["svg"] }) {
  return (
    <svg className="part-art" viewBox="0 0 64 64" aria-hidden="true">
      {svg.line && <path className="part-line" d={svg.line} />}
      {svg.fill && <path className="part-fill" d={svg.fill} />}
      {svg.cut && (
        <path
          className="part-cut"
          d={svg.cut}
          style={{ strokeWidth: svg.cutWidth ?? 6 }}
        />
      )}
    </svg>
  );
}
