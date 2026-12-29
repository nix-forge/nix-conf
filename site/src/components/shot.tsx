import type { ReactNode } from "react";
import { basePath } from "@/lib/shared";

/** A screenshot from site/public/shots, at the width of its container. */
export function Shot(props: {
  name: string;
  alt: string;
  eager?: boolean;
  children?: ReactNode;
}) {
  return (
    <figure className="shot not-prose">
      <img
        src={`${basePath}/shots/${props.name}.webp`}
        alt={props.alt}
        width={2560}
        height={1440}
        loading={props.eager ? "eager" : "lazy"}
      />
      {props.children && <figcaption>{props.children}</figcaption>}
    </figure>
  );
}
