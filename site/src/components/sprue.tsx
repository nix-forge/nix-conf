"use client";

import { type ReactNode, useState } from "react";
import { parts } from "@/lib/parts";
import { PartArt } from "./part-art";

/** A model-kit frame. Snap a module out of it to see how to use it. */
export function Sprue({ snippets }: { snippets: ReactNode[] }) {
  const [selected, setSelected] = useState(0);
  const part = parts[selected]!;

  return (
    <div className="min-w-0">
      <div className="sprue" role="group" aria-label="Modules">
        {parts.map(({ name, label, svg }, index) => (
          <div className="cell" key={name}>
            <button
              type="button"
              className="part"
              aria-pressed={index === selected}
              onClick={() => setSelected(index)}
            >
              <PartArt svg={svg} />
              <span>{label}</span>
            </button>
          </div>
        ))}
      </div>
      <div className="part-space">
        <div className="part-card">
          <p aria-live="polite">
            <strong>{part.summary}</strong> For {part.platforms}.
          </p>
          {snippets[selected]}
        </div>
      </div>
    </div>
  );
}
