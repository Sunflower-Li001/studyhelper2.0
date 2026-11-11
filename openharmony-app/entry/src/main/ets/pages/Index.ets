import router from '@ohos.router';
import { RoleType } from '../model/RoleType';

interface LightParticle {
  x: number;
  y: number;
  
  r: number;
  alpha: number;
  speed: number;
  angle: number;
}

@Entry
@Component
struct Index {
  @State card1Hover: boolean = false;
  @State card2Hover: boolean = false;
  @State particles: LightParticle[] = [];
  @State ambientGlow1: number = 0.07;
  @State ambientGlow2: number = 0.06;
  @State ambientGlow3: number = 0.05;
  @State ambientCard1Border: string = 'rgba(74,222,128,0.25)';
  @State ambientCard2Border: string = 'rgba(134,239,172,0.2)';
  private timerId: number = -1;
  private ambientPhase: number = 0;
  private readonly CANVAS_W: number = 420;
  private readonly CANVAS_H: number = 860;

  aboutToAppear(): void {
    this.initParticles();
    this.startAnimations();
  }

  aboutToDisappear(): void {
    clearInterval(this.timerId);
  }

  initParticles(): void {
    const arr: LightParticle[] = [];
    for (let i = 0; i < 25; i++) {
      arr.push({
        x: Math.random() * this.CANVAS_W,
        y: Math.random() * this.CANVAS_H,
        r: 1.5 + Math.random() * 2.5,
        alpha: 0.08 + Math.random() * 0.3,
        speed: 0.12 + Math.random() * 0.35,
        angle: Math.random() * Math.PI * 2,
      });
    }
    this.particles = arr;
  }

  startAnimations(): void {
    this.timerId = setInterval(() => {
      this.ambientPhase = (this.ambientPhase + 0.025) % (Math.PI * 2);
      this.ambientGlow1 = 0.07 + Math.sin(this.ambientPhase) * 0.03;
      this.ambientGlow2 = 0.06 + Math.sin(this.ambientPhase + 1.2) * 0.025;
      this.ambientGlow3 = 0.05 + Math.sin(this.ambientPhase + 2.5) * 0.02;
      this.ambientCard1Border = `rgba(74,222,128,${0.25 + Math.sin(this.ambientPhase + 0.5) * 0.15})`;
      this.ambientCard2Border = `rgba(134,239,172,${0.2 + Math.sin(this.ambientPhase + 1.5) * 0.15})`;

      for (let i = 0; i < this.particles.length; i++) {
        const p = this.particles[i];
        p.y = p.y - p.speed;
        p.x = p.x + Math.sin(p.y * 0.03 + p.angle) * 0.25;
        p.alpha = 0.08 + Math.random() * 0.3;
        if (p.y < -10) {
          p.y = this.CANVAS_H + 10;
          p.x = Math.random() * this.CANVAS_W;
        }
        if (p.x < -10) {
          p.x = this.CANVAS_W + 10;
        } else if (p.x > this.CANVAS_W + 10) {
          p.x = -10;
        }
      }
      this.particles = this.particles.slice();
    }, 70);
  }

  private openRole(role: RoleType): void {
    const url: string = role === RoleType.CLIENT ? 'pages/ClientPage' : 'pages/ServerPage';
    router.pushUrl({ url });
  }

  build(): void {
    Stack() {
      // 深色底层
      Column()
        .width('100%')
        .height('100%')
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
        .backgroundColor('#132a1a')

      // 森林背景图
      Image($r('app.media.zhuyemian'))
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Cover)
        .opacity(0.55)

      // 阳光光斑
      Column()
        .width(280).height(280)
        .borderRadius(140)
        .position({ x: -80, y: -60 })
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['rgba(253,224,71,0.08)', 0],
            ['rgba(253,224,71,0)', 1]
          ]
        })
        .opacity(this.ambientGlow1)
      Column()
        .width(200).height(200)
        .borderRadius(100)
        .position({ x: '65%', y: '3%' })
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['rgba(134,239,172,0.07)', 0],
            ['rgba(134,239,172,0)', 1]
          ]
        })
        .opacity(this.ambientGlow2)
      Column()
        .width(240).height(240)
        .borderRadius(120)
        .position({ x: '25%', y: '68%' })
        .linearGradient({
          direction: GradientDirection.Bottom,
          colors: [
            ['rgba(74,222,128,0.05)', 0],
            ['rgba(74,222,128,0)', 1]
          ]
        })
        .opacity(this.ambientGlow3)

      // 动态光点粒子
      ForEach(this.particles, (item: LightParticle) => {
        Circle({ width: item.r * 2, height: item.r * 2 })
          .fill('#FFFFFF')
          .opacity(item.alpha)
          .position({ x: item.x, y: item.y })
      }, (item: LightParticle): string => item.x.toString() + item.y.toString())

      // 主内容区域
      Scroll() {
        Column({ space: 14 }) {
          Row()
            .width('100%')
            .height(40)

          // 顶部标志区域
          Column({ space: 14 }) {
            Image($r('app.media.logo'))
              .width(68)
              .height(68)
              .borderRadius(18)
              .objectFit(ImageFit.Cover)

            Text('专注森林')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor('rgba(134,239,172,0.65)')
              .letterSpacing(8)

            Text('选择你的入口')
              .fontSize(14)
              .fontColor('rgba(255,255,255,0.4)')
              .letterSpacing(2)
          }
          .width('100%')
          .alignItems(HorizontalAlign.Center)
          .padding({ top: 6, bottom: 24 })

          // ── 左右并排选择卡片 ──
          Row({ space: 14 }) {

            // 观察者节点
            Column() {
              Column() {
                Image($r('app.media.client_icon'))
                  .width(48).height(48)
                  .borderRadius(16)
                  .objectFit(ImageFit.Cover)
                  .opacity(0.6)
              }
              .width(48).height(48)
              .borderRadius(16)
              .alignItems(HorizontalAlign.Center)
              .justifyContent(FlexAlign.Center)

              Column({ space: 3 }) {
                Text('观察者节点')
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')

                Text('学习行为感知')
                  .fontSize(12)
                  .fontColor('rgba(255,255,255,0.5)')
              }
              .alignItems(HorizontalAlign.Center)
              .width('100%')
              .padding({ top: 4 })
            }
            .layoutWeight(1)
            .aspectRatio(1)
            .backgroundColor('rgba(255,255,255,0.08)')
            .borderRadius(20)
            .border({ width: 1.5, color: this.ambientCard1Border })
            .alignItems(HorizontalAlign.Center)
            .justifyContent(FlexAlign.Center)
            .onClick(() => {
              this.openRole(RoleType.CLIENT);
            })
            .onHover((isHover: boolean) => {
              this.card1Hover = isHover;
            })
            .scale({
              x: this.card1Hover ? 1.04 : 1,
              y: this.card1Hover ? 1.04 : 1
            })

            // 森林核心
            Column() {
              Column() {
                Image($r('app.media.server_icon'))
                  .width(48).height(48)
                  .borderRadius(16)
                  .objectFit(ImageFit.Cover)
                  .opacity(0.6)
              }
              .width(48).height(48)
              .borderRadius(16)
              .alignItems(HorizontalAlign.Center)
              .justifyContent(FlexAlign.Center)

              Column({ space: 3 }) {
                Text('森林核心')
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor('#FFFFFF')

                Text('生态监控 · 成长系统')
                  .fontSize(12)
                  .fontColor('rgba(255,255,255,0.5)')
              }
              .alignItems(HorizontalAlign.Center)
              .width('100%')
              .padding({ top: 4 })
            }
            .layoutWeight(1)
            .aspectRatio(1)
            .backgroundColor('rgba(255,255,255,0.06)')
            .borderRadius(20)
            .border({ width: 1.5, color: this.ambientCard2Border })
            .alignItems(HorizontalAlign.Center)
            .justifyContent(FlexAlign.Center)
            .onClick(() => {
              this.openRole(RoleType.SERVER);
            })
            .onHover((isHover: boolean) => {
              this.card2Hover = isHover;
            })
            .scale({
              x: this.card2Hover ? 1.04 : 1,
              y: this.card2Hover ? 1.04 : 1
            })

          }
          .width('86%')
          .justifyContent(FlexAlign.Center)

          // 底部
          Text('v1.0 · 专注森林系统')
            .fontSize(11)
            .fontColor('rgba(255,255,255,0.18)')
            .letterSpacing(3)
            .padding({ top: 40, bottom: 50 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }
      .width('100%')
      .height('100%')
      .edgeEffect(EdgeEffect.None)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
  }
}
