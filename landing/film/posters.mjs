import sharp from "sharp"
const target = "../public/media"
await sharp("renders/master/0000.jpg").resize(1440).webp({quality: 87}).toFile(target+"/keyboard-poster.webp")
await sharp("renders/master/0450.jpg").webp({quality: 95}).toFile(target+"/mac-poster.webp")
