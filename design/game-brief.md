# Game Brief: EMBERWALL — Tường Lửa

## In your words
làm cho tôi một game bắn zombie mang tính thỏa mản. hỏa lực dồi giào, zombie đến như sóng tràn. bảo về tường thành, hệ thống turret. đồ họa đẹp mắt, hiệu ứng chân thật.
bạn tự thiết kế màn chơi. hãy làm tôi bất ngờ. bạn có thể yêu cầu làm bằng engine gì rồi để tôi tải. cần gì thì hỏi tôi

1. Who shoots: tự bắn và hệ thống turret
2. View: 3d
3. Feel: sóng tràn
4. Challenge: thường
5. Goal: thường
6. Look: bạn tự quyết định, đừng cho mưa. tôi muốn khói lửa, destruction.
Engine: trước khi làm bạn xem làm trên godot hay unity dễ hơn. tôi không cần bản demo web — picked Godot 4.7.2.

**Pitch:** Đứng trên ổ súng máy giữa bức tường thành cuối cùng, bạn cùng dàn turret xé nát hàng trăm zombie tràn tới như sóng — cầm cự đến bình minh.

**Genre:** tower defense + bắn súng trực tiếp (bạn tự bắn, turret giữ hai cánh)

**Controls:** Chuột ngắm · Chuột trái: súng máy hạng nặng · Chuột phải: súng phóng lựu · Space: đốt hào dầu · Q: pháo kích (khi thanh chuỗi diệt đầy) · Giữa đợt: click ô trên tường để xây/nâng cấp turret, sửa tường. *(guessed)*

**Question:** Bắn một biển zombie từ trên tường, cùng turret và đổ nát thật, có thấy đã tay suốt 10 đợt không?

**Hooks:** Biển zombie bị cày nát; tường bị phá thật (gạch văng, đoạn sập); lửa lan từ zombie này sang zombie khác.

**Intent:** payoff builds *(provisional)*

## Look and references
- Look: 3D đêm KHÔNG mưa — trời xanh đen lạnh, thành phố phía sau đang cháy hắt ánh cam; cột khói đen, xe cháy giữa cánh đồng, đèn pha quét, tro bay; đạn vạch vàng, chớp lửa đầu nòng, vỏ đạn văng; nổ có cầu lửa, sóng xung kích, mảnh vỡ vật lý và vết cháy xém trên đất. Zombie là hình người gầy có khớp tay chân cử động, chết thì văng mảnh. Every figure drawn, no emoji, no plain circles. *(provisional)*
- References: They Are Billions (biển zombie), World War Z (tháp xác người leo tường), Helldivers 2 (nổ, pháo kích). *(guessed)*
- View: 3D · Camera: sau lưng xạ thủ trên tháp giữa tường, nhìn xuống cánh đồng; rung theo bắn và nổ. *(inferred (strong))*

## First minute
Lửa trại trên tường; vài chục zombie lảo đảo ra từ khói. Bạn xả súng máy — đạn vạch xé chúng thành mảnh, tiền bay về góc màn hình. Một đám đông dồn cục: một quả lựu, cả cụm bay tung. Hết đợt 1, bạn xây turret Gatling đầu tiên. Đợt 2 có bọn chạy nhanh; khi chúng chạm chân tường, bạn đốt hào dầu — cả hàng bốc cháy, lửa lan sang đám phía sau. *(guessed)*

## Challenge
Đợt 3 có Brute bọc giáp đập tường, gạch bắt đầu vỡ. Đợt 5 (bất ngờ): zombie chồng thành **tháp xác** leo tường. Đợt 7: Bloater phát nổ phá đoạn tường. Đợt 10: **trùm Colossus** to như ngôi nhà, xé gạch ném vào bạn. Đoạn tường sập thì zombie tràn vào thành, mỗi con lọt vào −1 mạng; hết mạng là thua, chơi lại đêm. Giữa đợt tiêu tiền sửa tường, xây/nâng cấp turret. *(provisional)*

## Core loop
- Bắn và nổ để giết zombie → nhận tiền, nạp thanh chuỗi diệt
- Hết đợt → nghỉ: xây/nâng cấp turret, sửa tường
- Đợt sau đông hơn, có loại zombie mới → đổi chiến thuật
- Thắng khi trời sáng; thua khi thành hết mạng → chơi lại đêm

## Goal & fail state
- Thắng: cầm cự 10 đợt, hạ trùm, bình minh lên. *(provisional)*
- Thua: thành hết mạng vì zombie lọt qua tường sập. *(provisional)*

## Features
- [ ] Súng máy hạng nặng (quá nhiệt, đạn vạch, vỏ đạn, giật màn hình) + súng phóng lựu
- [ ] 3 turret × 3 cấp: Gatling, Súng phun lửa, Cối/rocket
- [ ] Tường 8 đoạn có máu: gạch vỡ văng, đoạn sập, sửa được
- [ ] 5 loại zombie (floor 4), mỗi loại tấn công khác nhau: Walker (bầy), Runner (nhanh), Brute (giáp, đập tường), Bloater (nổ phá tường), Colossus (trùm)
- [ ] Hào dầu (Space), pháo kích (Q), lửa lan giữa zombie
- [ ] Khói, lửa, xác xe cháy, đèn pha, tro, vết cháy xém; âm thanh tổng hợp bằng code
- [ ] 10 đợt, sự kiện tháp xác ở đợt 5, đêm → bình minh

## Your systems
- tự bắn · in the slice
- hệ thống turret · in the slice
- tường thành bị phá · in the slice

## Keep
-

## Avoid
- mưa
- bản demo web

## Out of scope
- Upgrade trees with several branches per tower: add it as a feature
- A campaign of maps: grow it
- Co-op defence on one screen: change it after play

## Build order
1. Đủ 10 đợt chơi trọn: súng + turret + tường bị phá + thắng/thua (Godot 4.7.2, prototypes/emberwall-concept/)

---
**Kill condition:** nếu sau hai vòng chỉnh vẫn không thấy đã tay.

**Who it's for / what they feel:** người thích bắn đã tay; cảm giác một mình giữ thành trước biển xác sống.

**Games you love / don't:** They Are Billions, World War Z, Helldivers 2 *(guessed)*
