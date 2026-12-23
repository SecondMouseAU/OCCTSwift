// #3681: `ThruSections` and `MakePipeShell` cannot join an L-shaped polygon to a circle.
//
// Both normalise the sections with `BRepFill_CompatibleWires`. With unequal edge counts it takes
// `SameNumberByPolarMethod`, which carries each vertex of one section to the other along the ray
// from the section's centroid OF LENGTH (BRepGProp::LinearProperties, `PlaneOfWire`). Two vertices
// on the same ray land on the same point, the counts stay unequal, and the status is
// BRepFill_ThruSectionErrorStatus_Failed (the `nbmin != nbmax` test at the end of that method).
// The symmetric L has its corner and its reflex vertex both at -135 degrees from that centroid.
//
// Build against the pinned kernel (X = .../OCCT.xcframework/macos-arm64):
//   clang++ -std=c++17 -ObjC++ -I$X/Headers probe.mm $X/libOCCT-macos.a \
//     -framework Foundation -framework AppKit -lz -lc++ -o probe && ./probe
//
// Status values: 0 Done, 3 ProfilesInconsistent, 6 Failed.
#include <BRepFill_CompatibleWires.hxx>
#include <BRepOffsetAPI_ThruSections.hxx>
#include <BRepBuilderAPI_MakePolygon.hxx>
#include <BRepBuilderAPI_MakeEdge.hxx>
#include <BRepBuilderAPI_MakeWire.hxx>
#include <BRepTools_WireExplorer.hxx>
#include <BRepCheck_Analyzer.hxx>
#include <BRepGProp.hxx>
#include <GProp_GProps.hxx>
#include <BRep_Tool.hxx>
#include <TopExp_Explorer.hxx>
#include <TopoDS.hxx>
#include <TopoDS_Wire.hxx>
#include <TopoDS_Shape.hxx>
#include <NCollection_Sequence.hxx>
#include <gp_Circ.hxx>
#include <gp_Ax2.hxx>
#include <Standard_Failure.hxx>
#include <cstdio>
#include <vector>
#include <cmath>
#include <BRepOffsetAPI_MakePipeShell.hxx>

static TopoDS_Wire poly(const std::vector<gp_Pnt>& p){BRepBuilderAPI_MakePolygon m;for(auto&q:p)m.Add(q);m.Close();return m.Wire();}
static TopoDS_Wire circle(double z,double r,double cx=0,double cy=0){
  gp_Circ c(gp_Ax2(gp_Pnt(cx,cy,z),gp_Dir(0,0,1)),r);
  return BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(c)).Wire();}
static TopoDS_Wire arcs(double z,double r,int n){
  gp_Circ c(gp_Ax2(gp_Pnt(0,0,z),gp_Dir(0,0,1)),r);BRepBuilderAPI_MakeWire m;
  for(int i=0;i<n;i++)m.Add(BRepBuilderAPI_MakeEdge(c,2*M_PI*i/n,2*M_PI*(i+1)/n));return m.Wire();}
static TopoDS_Wire ell(double z,double dx,double dy){
  double q[6][2]={{0,0},{4,0},{4,1.5},{1.5,1.5},{1.5,4},{0,4}};std::vector<gp_Pnt>p;
  for(auto&v:q)p.push_back(gp_Pnt(v[0]+dx,v[1]+dy,z));return poly(p);}
static int ne(const TopoDS_Wire&w){int n=0;for(BRepTools_WireExplorer e(w);e.More();e.Next())n++;return n;}

static void run(const char*name,const TopoDS_Wire&a,const TopoDS_Wire&b){
  printf("== %s\n",name);
  try{
    NCollection_Sequence<TopoDS_Shape>s;s.Append(a);s.Append(b);
    BRepFill_CompatibleWires g(s);g.Perform();
    printf(" CompatibleWires status=%d done=%d",(int)g.GetStatus(),g.IsDone());
    if(g.IsDone())printf(" edges=%d,%d",ne(TopoDS::Wire(g.Shape()(1))),ne(TopoDS::Wire(g.Shape()(2))));
    printf("\n");
  }catch(Standard_Failure&f){printf(" CompatibleWires threw %s %s\n",f.ExceptionType(),f.what());}
  for(int ruled=0;ruled<2;ruled++)for(int check=1;check>=0;check--){
    try{
      BRepOffsetAPI_ThruSections m(true,ruled);m.CheckCompatibility(check);m.AddWire(a);m.AddWire(b);m.Build();
      printf(" loft ruled=%d check=%d done=%d status=%d",ruled,check,m.IsDone(),(int)m.GetStatus());
      if(m.IsDone()){GProp_GProps p;BRepGProp::VolumeProperties(m.Shape(),p);
        printf(" valid=%d vol=%g type=%d",BRepCheck_Analyzer(m.Shape()).IsValid(),p.Mass(),m.Shape().ShapeType());}
      printf("\n");
    }catch(Standard_Failure&f){printf(" loft ruled=%d check=%d threw %s %s\n",ruled,check,f.ExceptionType(),f.what());}
  }
}
static TopoDS_Wire shape6(const double q[6][2]){std::vector<gp_Pnt>p;for(int i=0;i<6;i++)p.push_back(gp_Pnt(q[i][0],q[i][1],0));return poly(p);}
static void angles(const char*n,const TopoDS_Wire&w){
  GProp_GProps g;BRepGProp::LinearProperties(w,g);gp_Pnt c=g.CentreOfMass();
  printf("-- %s: linear centroid (%.4f, %.4f); vertex angles:",n,c.X(),c.Y());
  for(BRepTools_WireExplorer e(w);e.More();e.Next()){gp_Pnt p=BRep_Tool::Pnt(e.CurrentVertex());printf(" %.2f",atan2(p.Y()-c.Y(),p.X()-c.X())*180/M_PI);}
  printf("\n");}
static void sweep(const char*name,const TopoDS_Wire&a,const TopoDS_Wire&b){
  TopoDS_Wire spine=BRepBuilderAPI_MakeWire(BRepBuilderAPI_MakeEdge(gp_Pnt(0,0,0),gp_Pnt(0,0,20))).Wire();
  try{BRepOffsetAPI_MakePipeShell m(spine);m.SetMode(Standard_True);m.Add(a);m.Add(b);m.Build();
    printf("== %s: pipe shell done=%d\n",name,m.IsDone());
  }catch(Standard_Failure&f){printf("== %s: pipe shell threw %s %s\n",name,f.ExceptionType(),f.what());}
}
int main(){
  const double sym[6][2]={{-1,-1},{3,-1},{3,0.5},{0.5,0.5},{0.5,3},{-1,3}};
  const double asym[6][2]={{0,0},{5,0},{5,1.5},{1.5,1.5},{1.5,4},{0,4}};
  const double thick[6][2]={{0,0},{4,0},{4,2.5},{2.5,2.5},{2.5,4},{0,4}};
  angles("symmetric L (the issue)",shape6(sym));run("symmetric L / circle",shape6(sym),circle(20,2));
  run("circle / symmetric L",circle(0,2),ell(20,-1,-1));
  run("symmetric L, circle centre at the L's area centroid",ell(0,-1.5682,-1.5682),circle(20,2));
  sweep("symmetric L / circle",shape6(sym),circle(20,2));
  angles("asymmetric L (control)",shape6(asym));run("asymmetric L / circle",shape6(asym),circle(20,2));
  angles("thick L (control)",shape6(thick));run("thick L / circle",shape6(thick),circle(20,2));
  run("symmetric L / circle in 4 arcs",shape6(sym),arcs(20,2,4));
  run("symmetric L / circle in 6 arcs (workaround)",shape6(sym),arcs(20,2,6));
}
