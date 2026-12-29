{ fixes }: {
  used = fixes.apply "repair" null;
  again = fixes.apply "repair" null;
  wrapped = (import ./registry { }).apply "wrapped" null;
}
