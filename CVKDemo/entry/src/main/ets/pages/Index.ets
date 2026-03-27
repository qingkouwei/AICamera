import { faceDetector } from '@kit.CoreVisionKit';
import { image } from '@kit.ImageKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileIo } from '@kit.CoreFileKit';
import { photoAccessHelper } from '@kit.MediaLibraryKit';

const TAG = 'FaceDetectionDemo';

@Entry
@Component
struct Index {
  @State chooseImage: PixelMap | undefined = undefined; // 用户选择的图片资源
  @State dataValues: string = '待检测...'; // 界面显示的检测结果文本
  @State isDetecting: boolean = false; // 是否正在检测中
  @State faces: faceDetector.Face[] = []; // 存储检测得到的人脸数据对象
  @State imageWidth: number = 0; // 图片原始宽度
  @State imageHeight: number = 0; // 图片原始高度
  @State componentWidth: number = 0; // 显示区域宽度
  @State componentHeight: number = 0; // 显示区域高度

  private settings: RenderingContextSettings = new RenderingContextSettings(true);
  private context: CanvasRenderingContext2D = new CanvasRenderingContext2D(this.settings);

  build() {
    Navigation() {
      Column() {
        // 图片展示与交互区域
        this.ImageDisplayArea()

        // 结果展示区域
        this.ResultArea()

        Blank()

        // 控制操作区
        this.ControlButtons()
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F1F3F5')
      .padding({ bottom: 40 })
    }
    .title('核心视觉服务：人脸检测')
    .titleMode(NavigationTitleMode.Mini)
    .mode(NavigationMode.Stack)
  }

  @Builder
  ImageDisplayArea() {
    Stack() {
      if (this.chooseImage) {
        Image(this.chooseImage)
          .objectFit(ImageFit.Contain)
          .width('100%')
          .height('100%')
          .onAreaChange((_oldValue: Area, newValue: Area) => {
            this.componentWidth = Number(newValue.width);
            this.componentHeight = Number(newValue.height);
            this.drawFaces();
          })

        Canvas(this.context)
          .width('100%')
          .height('100%')
          .onReady(() => {
            this.drawFaces();
          })
      } else {
        Column({ space: 16 }) {
          SymbolGlyph($r('sys.symbol.picture'))
            .fontSize(80)
            .fontColor(['#999999'])
          Text('请选择一张包含人脸的图片')
            .fontSize(16)
            .fontColor('#666666')
        }
        .justifyContent(FlexAlign.Center)
        .width('90%')
        .height('100%')
        .backgroundColor(Color.White)
        .borderRadius(24)
        .shadow({ radius: 10, color: '#10000000', offsetY: 4 })
      }

      if (this.isDetecting) {
        Column() {
          LoadingProgress()
            .width(60)
            .height(60)
            .color('#007DFF')
          Text('AI 处理中...')
            .fontSize(14)
            .fontColor('#007DFF')
            .margin({ top: 12 })
        }
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#CCFFFFFF')
        .width('100%')
        .height('100%')
        .borderRadius(24)
      }
    }
    .width('92%')
    .height('55%')
    .margin({ top: 20 })
    .clip(true)
  }

  @Builder
  ResultArea() {
    Column() {
      Row() {
        SymbolGlyph($r('sys.symbol.list_bullet'))
          .fontSize(20)
          .fontColor(['#007DFF'])
          .margin({ right: 8 })
        Text('分析报告')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1A1A1A')
      }
      .width('100%')
      .margin({ bottom: 12 })

      Scroll() {
        Text(this.dataValues)
          .fontSize(15)
          .fontColor('#444444')
          .lineHeight(22)
          .width('100%')
      }
      .width('100%')
      .height(120)
      .padding(16)
      .backgroundColor(Color.White)
      .borderRadius(16)
      .shadow({ radius: 8, color: '#08000000', offsetY: 2 })
    }
    .width('92%')
    .margin({ top: 24 })
  }

  @Builder
  ControlButtons() {
    Row({ space: 16 }) {
      Button('选择照片')
        .type(ButtonType.Capsule)
        .backgroundColor('#007DFF')
        .width('44%')
        .height(52)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .onClick(() => {
          void this.selectImage();
        })

      Button('执行检测')
        .type(ButtonType.Capsule)
        .backgroundColor(this.chooseImage ? '#007DFF' : '#BED9FF')
        .enabled(this.isDetecting ? false : (this.chooseImage ? true : false))
        .width('44%')
        .height(52)
        .fontSize(17)
        .fontWeight(FontWeight.Medium)
        .onClick(() => {
          void this.detectFace();
        })
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
  }

  private async selectImage() {
    try {
      let photoPicker = new photoAccessHelper.PhotoViewPicker();
      let res = await photoPicker.select({
        MIMEType: photoAccessHelper.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: 1
      });

      if (res.photoUris.length > 0) {
        await this.loadImage(res.photoUris[0]);
      }
    } catch (err) {
      hilog.error(0x0000, TAG, `Picker failed: ${JSON.stringify(err)}`);
    }
  }

  private async loadImage(uri: string) {
    try {
      let file = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      let imageSource = image.createImageSource(file.fd);
      let pixelMap = await imageSource.createPixelMap({
        editable: true,
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888
      });

      this.chooseImage = pixelMap;
      let info = await pixelMap.getImageInfo();
      this.imageWidth = info.size.width;
      this.imageHeight = info.size.height;

      this.faces = [];
      this.dataValues = '图片已加载，点击“执行检测”开启 AI 分析。';
      this.context.clearRect(0, 0, this.componentWidth, this.componentHeight);

      await fileIo.close(file);
    } catch (error) {
      hilog.error(0x0000, TAG, `Load image failed: ${JSON.stringify(error)}`);
      this.dataValues = '读取图片文件失败，请重试。';
    }
  }

  private async detectFace() {
    if (!this.chooseImage) return;

    this.isDetecting = true;
    this.dataValues = 'AI 正在扫描面部特征...';

    try {
      await faceDetector.init();

      let visionInfo: faceDetector.VisionInfo = {
        pixelMap: this.chooseImage,
      };

      let data: faceDetector.Face[] = await faceDetector.detect(visionInfo);

      if (data.length === 0) {
        this.dataValues = '未在该图片中识别到清晰的面部。建议：\n1. 确保光线充足\n2. 避免大角度侧脸\n3. 保证面部无遮挡';
        this.faces = [];
        this.context.clearRect(0, 0, this.componentWidth, this.componentHeight);
      } else {
        let result = `AI 扫描完成，共探测到 ${data.length} 个面部目标：\n\n`;
        data.forEach((face: faceDetector.Face, index: number) => {
          result += `目标 #${index + 1}：\n`;
          result += `• 置信评分：${(face.probability * 100).toFixed(1)}%\n`;
          result += `• 空间姿态：仰俯 ${face.pose.pitch.toFixed(0)}°, 偏航 ${face.pose.yaw.toFixed(0)}°, 翻滚 ${face.pose.roll.toFixed(0)}°\n\n`;
        });
        this.dataValues = result;
        this.faces = data;
        this.drawFaces();
      }
    } catch (error) {
      let err = error as BusinessError;
      this.dataValues = `检测异常: ${err.message} (Code: ${err.code})`;
    } finally {
      this.isDetecting = false;
      await faceDetector.release();
    }
  }

  private drawFaces() {
    if (!this.context || this.faces.length === 0 || this.imageWidth === 0 || this.componentWidth === 0) {
      return;
    }

    this.context.clearRect(0, 0, this.componentWidth, this.componentHeight);

    const canvasRatio = this.componentWidth / this.componentHeight;
    const imageRatio = this.imageWidth / this.imageHeight;

    let scale: number = 1;
    let offsetX: number = 0;
    let offsetY: number = 0;

    if (imageRatio > canvasRatio) {
      scale = this.componentWidth / this.imageWidth;
      offsetY = (this.componentHeight - this.imageHeight * scale) / 2;
    } else {
      scale = this.componentHeight / this.imageHeight;
      offsetX = (this.componentWidth - this.imageWidth * scale) / 2;
    }

    this.context.strokeStyle = '#007DFF';
    this.context.lineWidth = 3;
    this.context.lineJoin = 'round';
    
    this.faces.forEach((face: faceDetector.Face, index: number) => {
      const x = face.rect.left * scale + offsetX;
      const y = face.rect.top * scale + offsetY;
      const w = face.rect.width * scale;
      const h = face.rect.height * scale;

      this.context.strokeRect(x, y, w, h);
      
      this.context.fillStyle = '#CC007DFF';
      this.context.fillRect(x, y - 24, 40, 24);
      
      this.context.fillStyle = '#FFFFFF';
      this.context.font = '16px sans-serif';
      this.context.fillText(`${index + 1}`, x + 12, y - 6);
    });
  }
}
