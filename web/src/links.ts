export const repo = "https://github.com/dbrrt/ultra-z64";

/** The address of the home page, with a slash at the end. */
export const home = import.meta.env.BASE_URL.replace(/\/?$/, "/");
export const play = `${home}play/`;

/** A page of docs/, which OpenMint builds into the docs folder of this site. */
export function docs(page = ""): string {
  return page ? `${home}docs/${page}/` : `${home}docs/`;
}
